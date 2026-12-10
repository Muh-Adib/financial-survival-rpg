pub mod auth_sync;
pub mod companion_mcp;
pub mod domain;
pub mod p2_extensions;
pub mod pg_store;
pub mod rpg;
pub mod server;

use sha2::{Digest, Sha256};
use std::fmt;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ApiError {
    pub status: u16,
    pub code: &'static str,
    pub message: String,
}

impl ApiError {
    pub fn new(status: u16, code: &'static str, message: impl Into<String>) -> Self {
        Self {
            status,
            code,
            message: message.into(),
        }
    }
    pub fn bad_request(msg: impl Into<String>) -> Self {
        Self::new(400, "BAD_REQUEST", msg)
    }
    pub fn unauthorized(msg: impl Into<String>) -> Self {
        Self::new(401, "UNAUTHORIZED", msg)
    }
    pub fn forbidden(msg: impl Into<String>) -> Self {
        Self::new(403, "FORBIDDEN", msg)
    }
    pub fn conflict(code: &'static str, msg: impl Into<String>) -> Self {
        Self::new(409, code, msg)
    }
    pub fn unprocessable(code: &'static str, msg: impl Into<String>) -> Self {
        Self::new(422, code, msg)
    }
    pub fn service_unavailable(msg: impl Into<String>) -> Self {
        Self::new(503, "LOCK_TIMEOUT_RETRY", msg)
    }
}

impl fmt::Display for ApiError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "HTTP {} [{}]: {}", self.status, self.code, self.message)
    }
}

impl std::error::Error for ApiError {}

/// Checked i128 addition returning i64 or explicit overflow error (`FND-10`).
pub fn checked_add_i64(a: i64, b: i64) -> Result<i64, ApiError> {
    let sum = (a as i128)
        .checked_add(b as i128)
        .ok_or_else(|| ApiError::unprocessable("ERR_OVERFLOW_I128", "i128 arithmetic overflow"))?;
    i64::try_from(sum)
        .map_err(|_| ApiError::unprocessable("ERR_OVERFLOW_I64", "monetary i64 bounds exceeded"))
}

pub fn checked_sub_i64(a: i64, b: i64) -> Result<i64, ApiError> {
    let diff = (a as i128)
        .checked_sub(b as i128)
        .ok_or_else(|| ApiError::unprocessable("ERR_OVERFLOW_I128", "i128 arithmetic overflow"))?;
    i64::try_from(diff)
        .map_err(|_| ApiError::unprocessable("ERR_OVERFLOW_I64", "monetary i64 bounds exceeded"))
}

pub fn sha256_hex(input: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(input);
    let out = hasher.finalize();
    let mut s = String::with_capacity(64);
    for b in out {
        use std::fmt::Write;
        let _ = write!(&mut s, "{:02x}", b);
    }
    s
}

/// Validates JSON strictly contains integer minor units (never bools or floats).
pub fn parse_strict_minor(val: &serde_json::Value) -> Result<i64, ApiError> {
    if val.is_boolean() {
        return Err(ApiError::bad_request("boolean cannot represent money"));
    }
    if let Some(n) = val.as_i64() {
        return Ok(n);
    }
    if let Some(s) = val.as_str() {
        if s.contains('.') {
            return Err(ApiError::bad_request("floating decimal string forbidden for minor units"));
        }
        return s
            .parse::<i64>()
            .map_err(|_| ApiError::unprocessable("ERR_OVERFLOW_I64", "invalid i64 minor string"));
    }
    Err(ApiError::bad_request("money requires strict integer minor units or decimal-free integer string"))
}
