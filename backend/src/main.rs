use fsr_backend::auth_sync::AuthAndSyncService;
use fsr_backend::domain::{CycleType, ScopeLedger};
use fsr_backend::server::{serve_once_on_stream, AppState};
use std::net::TcpListener;
use std::sync::{Arc, Mutex};

fn main() {
    let addr = std::env::args()
        .nth(1)
        .unwrap_or_else(|| "127.0.0.1:8080".to_string());
    let state = AppState {
        ledger: Arc::new(Mutex::new(ScopeLedger::new(
            "scope_demo",
            "2026-12-01",
            "2026-12-31",
            CycleType::AnchorPayday,
        ))),
        auth_sync: Arc::new(Mutex::new(AuthAndSyncService::new(false))),
    };
    let listener = TcpListener::bind(&addr).expect("bind failed");
    println!("FSR backend listening on http://{addr}");
    for stream in listener.incoming().flatten() {
        let st = state.clone();
        std::thread::spawn(move || serve_once_on_stream(&st, stream));
    }
}
