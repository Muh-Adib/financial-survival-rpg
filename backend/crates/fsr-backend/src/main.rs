//! Minimal Axum entrypoint for W1-03 (`ADR-0008`).
//! Only exposes `/healthz` (zero unauthenticated `/v1/*` data or arbitrary SQL endpoints).
//! Authenticated principal -> server-derived `owner_scope_id` binding is gated on `W3-01`.

use axum::{
    http::{header, HeaderValue, StatusCode},
    response::{IntoResponse, Response},
    routing::get,
    Json, Router,
};
use serde::Serialize;
use storage_pg::StorageError;

#[derive(Debug, Serialize)]
pub struct HealthResponse {
    pub status: &'static str,
    pub service: &'static str,
}

#[derive(Debug)]
pub struct AppError(pub StorageError);

impl From<StorageError> for AppError {
    fn from(err: StorageError) -> Self {
        Self(err)
    }
}

impl IntoResponse for AppError {
    fn into_response(self) -> Response {
        let (status, code) = match &self.0 {
            StorageError::LockTimeout => (StatusCode::SERVICE_UNAVAILABLE, "SCOPE_LOCK_TIMEOUT"),
            StorageError::IdempotencyPayloadMismatch => {
                (StatusCode::CONFLICT, "IDEMPOTENCY_PAYLOAD_MISMATCH")
            }
            StorageError::OpenCycleExists => (StatusCode::CONFLICT, "OPEN_CYCLE_EXISTS"),
            StorageError::CycleDraftNotOpen => (StatusCode::CONFLICT, "CYCLE_DRAFT_NOT_OPEN"),
            StorageError::CycleClosed => (StatusCode::CONFLICT, "CYCLE_CLOSED"),
            StorageError::StaleCycleSnapshot { .. } => {
                (StatusCode::CONFLICT, "STALE_CYCLE_SNAPSHOT")
            }
            StorageError::UnauthorizedOrCrossScope | StorageError::AppendOnlyViolation => {
                (StatusCode::FORBIDDEN, "FORBIDDEN")
            }
            StorageError::NotFound => (StatusCode::NOT_FOUND, "NOT_FOUND"),
            StorageError::InvalidLockTimeout | StorageError::Domain(_) => {
                (StatusCode::UNPROCESSABLE_ENTITY, "DOMAIN_INVARIANT_ERROR")
            }
            StorageError::Database(_) | StorageError::Migration(_) => {
                (StatusCode::INTERNAL_SERVER_ERROR, "INTERNAL_ERROR")
            }
        };
        let mut response = (
            status,
            Json(serde_json::json!({
                "code": code,
                "message": self.0.to_string()
            })),
        )
            .into_response();
        if status == StatusCode::SERVICE_UNAVAILABLE {
            response
                .headers_mut()
                .insert(header::RETRY_AFTER, HeaderValue::from_static("1"));
        }
        response
    }
}

pub fn app_router() -> Router {
    Router::new().route("/healthz", get(healthz))
}

async fn healthz() -> Json<HealthResponse> {
    Json(HealthResponse {
        status: "ok",
        service: "fsr-backend",
    })
}

#[tokio::main]
async fn main() {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0")
        .await
        .expect("bind ephemeral localhost port");
    axum::serve(listener, app_router())
        .await
        .expect("serve axum");
}

#[cfg(test)]
mod tests {
    use super::*;
    use domain_ledger::{DomainError, PocketType};

    #[test]
    fn maps_lock_timeout_to_503_retry_after() {
        let resp = AppError(StorageError::LockTimeout).into_response();
        assert_eq!(resp.status(), StatusCode::SERVICE_UNAVAILABLE);
        assert_eq!(resp.headers().get(header::RETRY_AFTER).unwrap(), "1");
    }

    #[test]
    fn maps_protected_pocket_and_cycle_conflict_errors() {
        let resp = AppError(StorageError::Domain(
            DomainError::ProtectedPocketConsentRequired {
                pocket_id: uuid::Uuid::nil(),
                pocket_type: PocketType::Vault,
            },
        ))
        .into_response();
        assert_eq!(resp.status(), StatusCode::UNPROCESSABLE_ENTITY);

        let conflict = AppError(StorageError::IdempotencyPayloadMismatch).into_response();
        assert_eq!(conflict.status(), StatusCode::CONFLICT);

        let draft_conflict = AppError(StorageError::CycleDraftNotOpen).into_response();
        assert_eq!(draft_conflict.status(), StatusCode::CONFLICT);

        let stale_conflict = AppError(StorageError::StaleCycleSnapshot {
            expected: 1,
            actual: 2,
        })
        .into_response();
        assert_eq!(stale_conflict.status(), StatusCode::CONFLICT);

        let bad_timeout = AppError(StorageError::InvalidLockTimeout).into_response();
        assert_eq!(bad_timeout.status(), StatusCode::UNPROCESSABLE_ENTITY);
    }

    #[tokio::test]
    async fn healthz_endpoint_serves_ok_json() {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};

        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let addr = listener.local_addr().unwrap();
        let server = tokio::spawn(async move {
            axum::serve(listener, app_router()).await.unwrap();
        });

        let mut stream = tokio::net::TcpStream::connect(addr).await.unwrap();
        stream
            .write_all(b"GET /healthz HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
            .await
            .unwrap();
        let mut buf = String::new();
        stream.read_to_string(&mut buf).await.unwrap();
        assert!(buf.starts_with("HTTP/1.1 200 OK"));
        assert!(buf.contains("\"status\":\"ok\""));
        server.abort();
    }
}
