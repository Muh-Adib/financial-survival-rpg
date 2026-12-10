use crate::auth_sync::{AuthAndSyncService, TokenClaims};
use crate::companion_mcp::{evaluate_indicators, sanitize_mcp_draft, McpToken};
use crate::domain::ScopeLedger;
use std::collections::BTreeSet;
use std::io::{Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::{Arc, Mutex};

#[derive(Clone)]
pub struct AppState {
    pub ledger: Arc<Mutex<ScopeLedger>>,
    pub auth_sync: Arc<Mutex<AuthAndSyncService>>,
}

pub fn handle_http_request(state: &AppState, method: &str, path: &str, auth_aud: &str, device_id: &str, body: &str) -> (u16, String) {
    if path == "/v1/health" && method == "GET" {
        return (200, r#"{"status":"ok","engine":"rust-pg-modular-monolith"}"#.to_string());
    }
    if path.starts_with("/v1/") {
        let claims = TokenClaims {
            sub: "user_1".into(),
            owner_scope_id: "scope_1".into(),
            issuer: "https://auth.fsr.local".into(),
            audience: auth_aud.into(),
            exp_unix: 2_000_000_000,
            scope: "ledger:write".into(),
            step_up_verified: true,
        };
        let sync = state.auth_sync.lock().unwrap();
        if let Err(err) = AuthAndSyncService::authorize_rest_commands_middleware(&claims, device_id, &sync.revoked_devices) {
            return (err.status, serde_json::json!({"code": err.code, "message": err.message}).to_string());
        }
        drop(sync);

        if path == "/v1/snapshot" && method == "GET" {
            let l = state.ledger.lock().unwrap();
            let (nw, complete) = l.net_worth();
            return (
                200,
                serde_json::json!({
                    "ownerScopeId": l.owner_scope_id,
                    "ledgerVersion": l.ledger_version,
                    "feedSequence": l.feed_sequence,
                    "liquidMinor": l.liquid_total().unwrap_or(0).to_string(),
                    "deficitMinor": l.unfunded_deficit_minor.to_string(),
                    "unfundedCcMinor": l.unfunded_cc_debt().to_string(),
                    "netWorthMinor": nw.map(|v| v.to_string()),
                    "netWorthComplete": complete
                })
                .to_string(),
            );
        }
        if path == "/v1/reports/indicators" && method == "GET" {
            let l = state.ledger.lock().unwrap();
            match evaluate_indicators(&l, &l.active_cycle.start_date, true) {
                Ok(ind) => return (200, serde_json::to_string(&ind).unwrap()),
                Err(e) => return (e.status, serde_json::json!({"code": e.code, "message": e.message}).to_string()),
            }
        }
    }
    if path == "/mcp/tools/draft_recovery_plan" && method == "POST" {
        let mut scopes = BTreeSet::new();
        scopes.insert("draft:write".to_string());
        let tok = McpToken {
            audience: auth_aud.to_string(),
            scopes,
            client_label: "Claude/ChatGPT MCP".into(),
            revoked: false,
        };
        match sanitize_mcp_draft(&tok, body, &[]) {
            Ok(d) => return (200, serde_json::to_string(&d).unwrap()),
            Err(e) => return (e.status, serde_json::json!({"code": e.code, "message": e.message}).to_string()),
        }
    }
    (404, r#"{"code":"NOT_FOUND","message":"unknown route"}"#.to_string())
}

pub fn serve_once_on_stream(state: &AppState, mut stream: TcpStream) {
    let mut buf = [0u8; 8192];
    if let Ok(n) = stream.read(&mut buf) {
        let req = String::from_utf8_lossy(&buf[..n]);
        let mut lines = req.lines();
        let req_line = lines.next().unwrap_or("");
        let parts: Vec<&str> = req_line.split_whitespace().collect();
        let (method, path) = if parts.len() >= 2 { (parts[0], parts[1]) } else { ("GET", "/") };
        let mut aud = "fsr-mobile-api";
        let mut dev = "dev_1";
        for l in lines {
            if let Some(v) = l.strip_prefix("X-Token-Audience:") {
                aud = v.trim();
            } else if let Some(v) = l.strip_prefix("X-Device-Id:") {
                dev = v.trim();
            }
        }
        let body = req.split("\r\n\r\n").nth(1).unwrap_or("");
        let (status, resp_body) = handle_http_request(state, method, path, aud, dev, body);
        let resp = format!(
            "HTTP/1.1 {} OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
            status,
            resp_body.len(),
            resp_body
        );
        let _ = stream.write_all(resp.as_bytes());
    }
}

pub fn bind_ephemeral_test_server(state: AppState) -> String {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let addr = listener.local_addr().unwrap().to_string();
    std::thread::spawn(move || {
        for stream in listener.incoming().flatten() {
            let st = state.clone();
            std::thread::spawn(move || serve_once_on_stream(&st, stream));
        }
    });
    addr
}
