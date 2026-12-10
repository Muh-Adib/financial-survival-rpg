use fsr_backend::auth_sync::{AuthAndSyncService, AuthProvider, FeedEntry, TokenClaims};
use fsr_backend::companion_mcp::{
    evaluate_indicators, generate_offline_insight, sanitize_mcp_draft, simulate_what_if,
    LocalLifeKnowledgeProfile, McpToken, SimulationInput,
};
use fsr_backend::domain::{
    AccountClass, AccountSubtype, CycleType, PocketType, ScopeLedger, parse_yyyymmdd, days_between,
};
use fsr_backend::p2_extensions::{
    craft_deterministic_badge, CrossScopeMode, FxLot, PartyMember, PartyRole, PartyScope,
};
use fsr_backend::pg_store::{PgLedgerStore, DEFAULT_APP_PG_URL};
use fsr_backend::rpg::{level_for_xp, CosmeticUnlock, EvidenceKind, QuestStatus, RpgEngine};
use fsr_backend::server::{bind_ephemeral_test_server, AppState};
use fsr_backend::{checked_add_i64, parse_strict_minor};
use serde_json::Value;
use std::collections::{BTreeMap, BTreeSet};
use std::io::{Read, Write};
use std::net::TcpStream;
use std::sync::{Arc, Mutex};

fn setup_rich_ledger() -> ScopeLedger {
    let mut l = ScopeLedger::new("scope_main", "2026-12-01", "2026-12-25", CycleType::AnchorPayday);
    l.add_account("A", AccountClass::OnBudgetLiquid, AccountSubtype::Bank);
    l.add_account("B", AccountClass::OnBudgetLiquid, AccountSubtype::Ewallet);
    l.add_account("C1", AccountClass::Liability, AccountSubtype::CreditCard);
    l.add_account("C2", AccountClass::Liability, AccountSubtype::CreditCard);
    l
}

#[test]
fn test_all_52_canonical_corpus_and_edge_vectors() {
    let corpus_raw = std::fs::read_to_string("../spec/golden/financial_posting_corpus.v1.json")
        .expect("read shared W1-04 golden corpus");
    let v: Value = serde_json::from_str(&corpus_raw).unwrap();
    let cases = v["canonical_cases"].as_array().unwrap();
    assert_eq!(cases.len(), 52, "Expected exact 52 canonical F-cases");
    for item in cases {
        let id = item["id"].as_str().unwrap();
        let dr_sum: i128 = item["dr_legs"]
            .as_array()
            .unwrap()
            .iter()
            .map(|leg| parse_strict_minor(&leg["amount_minor"]).unwrap() as i128)
            .sum();
        let cr_sum: i128 = item["cr_legs"]
            .as_array()
            .unwrap()
            .iter()
            .map(|leg| parse_strict_minor(&leg["amount_minor"]).unwrap() as i128)
            .sum();
        assert_eq!(dr_sum, cr_sum, "corpus {id} unbalanced");
        let p_sum: i128 = item["pocket_deltas"]
            .as_array()
            .unwrap()
            .iter()
            .map(|pd| parse_strict_minor(&pd["delta_minor"]).unwrap() as i128)
            .sum();
        let d_liq = parse_strict_minor(&item["delta_liquid_minor"]).unwrap() as i128;
        assert_eq!(p_sum, d_liq, "corpus {id} allocation delta mismatch");
    }

    // Checked i128 overflow edge vector (`OVERFLOW_CHECKED_I128`)
    let a = parse_strict_minor(&v["edge_vectors"]["OVERFLOW_CHECKED_I128"]["a_minor"]).unwrap();
    let b = parse_strict_minor(&v["edge_vectors"]["OVERFLOW_CHECKED_I128"]["b_minor"]).unwrap();
    assert!(checked_add_i64(a, b).is_err(), "overflow MUST reject");
    assert!(parse_strict_minor(&serde_json::json!(true)).is_err(), "bool rejected");
    assert!(parse_strict_minor(&serde_json::json!(12.5)).is_err(), "float rejected");

    // DST 23h/25h calendar boundary (`DST_BOUNDARY_23H_25H`)
    let s_d = parse_yyyymmdd("2026-03-07").unwrap();
    let e_d = parse_yyyymmdd("2026-03-09").unwrap();
    assert_eq!(days_between(s_d, e_d), 2);
}

#[test]
fn test_od01_to_od05_financial_semantics_and_asset_model_a() {
    let mut l = setup_rich_ledger();
    // F01a opening 1,000,000 -> UNALLOCATED +1,000,000
    assert_eq!(l.post_opening_cash("k_open", "h1", "A", 1_000_000, "2026-12-01T09:00:00+07:00").unwrap().0, 201);
    assert_eq!(l.post_opening_cash("k_open2", "h2", "A", 500_000, "2026-12-01T09:05:00+07:00").unwrap_err().status, 409);

    // Move 400k -> VAULT, 300k -> OPERATIONAL, 200k -> INVESTMENT
    l.post_reallocate("r1", "hr1", "UNALLOCATED", "VAULT", 400_000, false, "2026-12-01T09:10:00+07:00").unwrap();
    l.post_reallocate("r2", "hr2", "UNALLOCATED", "OPERATIONAL", 300_000, false, "2026-12-01T09:11:00+07:00").unwrap();
    l.post_reallocate("r3", "hr3", "UNALLOCATED", "INVESTMENT", 200_000, false, "2026-12-01T09:12:00+07:00").unwrap();

    // Protected Vault cannot move without consent
    assert_eq!(
        l.post_reallocate("r_bad", "hrb", "VAULT", "OPERATIONAL", 100_000, false, "2026-12-01T09:15:00+07:00").unwrap_err().code,
        "PROTECTED_CONSENT_REQUIRED"
    );

    // F17: Outflow > cash without overdraft flag persists 202 NEEDS_RECONCILIATION safely
    let (st_f17, _) = l.post_expense("f17", "hf17", "A", "OPERATIONAL", 2_000_000, "2026-12-02T10:00:00+07:00", false, "Expense:Food").unwrap();
    assert_eq!(st_f17, 202);
    assert_eq!(l.inbox_needs_reconciliation.len(), 1);

    // F34 Deterministic Split: Op=300k, pay 100k cash + 250k CC C1 -> cash first (Op 300->200), CC reserve second (Op->0, R_c1=200k, UnfundedCC=50k)
    l.post_split_cash_cc("f34", "hf34", "A", "C1", "OPERATIONAL", 100_000, 250_000, "2026-12-02T11:00:00+07:00").unwrap();
    assert_eq!(l.pockets["OPERATIONAL"].balance_minor, 0);
    assert_eq!(l.pockets["CC_RESERVE:C1"].balance_minor, 200_000);
    assert_eq!(l.unfunded_cc_debt(), 50_000);
    assert_eq!(l.unfunded_deficit_minor, 0);

    // OD-04b A: release cap R_C1 <= max(200k - 250k, 0) = 0 (must fail!)
    assert_eq!(
        l.post_reallocate("rc_bad", "hrc", "CC_RESERVE:C1", "UNALLOCATED", 10_000, true, "2026-12-02T11:05:00+07:00").unwrap_err().code,
        "RC_RELEASE_CAP_EXCEEDED"
    );

    // Asset Model A partial disposal + UNKNOWN valuation + Net Worth (`F18`, `F19`, `F20`)
    l.post_asset_purchase("f18", "hf18", "A", "INVESTMENT", "gold1", "GOLD", 3, 150_000, 5_000, "2026-12-03T10:00:00+07:00").unwrap();
    l.update_asset_valuation("gold1", None, "2026-12-03T11:00:00+07:00").unwrap();
    assert!(!l.net_worth().1, "UNKNOWN valuation marks NW incomplete");
    l.update_asset_valuation("gold1", Some(180_000), "2026-12-03T12:00:00+07:00").unwrap();
    l.post_asset_disposal("f20_p1", "hd1", "A", "gold1", 1, 65_000, 1_000, "2026-12-04T10:00:00+07:00").unwrap();
    l.post_asset_disposal("f20_p2", "hd2", "A", "gold1", 2, 130_000, 2_000, "2026-12-04T11:00:00+07:00").unwrap();
    assert_eq!(l.assets["gold1"].remaining_cost_minor, 0);

    // OD-03 A: positive recon enters non-spendable hold UNCLASSIFIED_REVIEW, then bounded reclass
    let (_, recon_tx) = l.post_reconcile_positive("f29", "hf29", "A", 120_000, "2026-12-05T10:00:00+07:00").unwrap();
    assert_eq!(l.pockets["UNCLASSIFIED_REVIEW"].balance_minor, 120_000);
    assert_eq!(l.reclassify_positive_to_income(&recon_tx, 150_000, "2026-12-05T10:05:00+07:00").unwrap_err().code, "RECLASS_EXCEEDS_REMAINING");
    l.reclassify_positive_to_income(&recon_tx, 120_000, "2026-12-05T10:06:00+07:00").unwrap();
    assert_eq!(l.pockets["UNCLASSIFIED_REVIEW"].balance_minor, 0);

    // OD-01 A Overdraft + F16b sweep: ensure Op covers both cash_now and 40k overdraft reserve
    let cash_now = l.accounts["A"].balance_minor;
    l.post_income("f16_topup_a", "htop", "B", cash_now + 60_000, "2026-12-06T08:55:00+07:00", 0).unwrap();
    l.post_reallocate("r_op", "hrop", "UNALLOCATED", "OPERATIONAL", cash_now + 60_000, false, "2026-12-06T09:00:00+07:00").unwrap();
    l.post_expense("f16_od", "hod", "A", "OPERATIONAL", cash_now + 40_000, "2026-12-06T10:00:00+07:00", true, "Expense:Emergency").unwrap();
    assert_eq!(l.accounts["OVERDRAFT:A"].balance_minor, 40_000);
    assert_eq!(l.pockets["OVERDRAFT_RESERVE:A"].balance_minor, 40_000);
    l.post_income("f16b_dep", "hdep", "A", 100_000, "2026-12-07T09:00:00+07:00", 0).unwrap();
    assert_eq!(l.accounts["OVERDRAFT:A"].balance_minor, 0);
    assert_eq!(l.pockets["OVERDRAFT_RESERVE:A"].balance_minor, 0);

    // OD-02 A Active income reduction blocked by Vault -> PENDING_CORRECTION
    let (_, inc2) = l.post_income("inc2", "hinc2", "B", 500_000, "2026-12-08T09:00:00+07:00", 0).unwrap();
    let cur_u = l.pockets["UNALLOCATED"].balance_minor;
    l.post_reallocate("mv_v", "hmv", "UNALLOCATED", "VAULT", cur_u, false, "2026-12-08T09:05:00+07:00").unwrap();
    let res = l.attempt_active_income_reduction(&inc2, 400_000, "2026-12-08T09:10:00+07:00").unwrap();
    assert!(res.is_err(), "OD-02 A parks Vault-blocked active reversal into PENDING_CORRECTION");

    // Multi-pool CP02 + Timeline Anchor DUE_TODAY vs OVERTIME +1 + Fixed Horizon +1 + Cycle Close OD-05c
    l.add_pocket("OP_HEALTH", PocketType::Operational, "HEALTH");
    assert_eq!(l.cycle_horizon("2026-12-25").unwrap().0, fsr_backend::domain::CycleStatus::DueToday);
    assert_eq!(l.cycle_horizon("2026-12-26").unwrap().1, 1); // Overtime +1 on next day
    l.active_cycle.carry_forward_minor = 45_000;
    l.close_and_open_cycle("cyc_2", "2026-12-26", "2027-01-04", CycleType::FixedHorizon).unwrap();
    assert_eq!(l.cycle_horizon("2027-01-04").unwrap().3, 1); // Fixed Horizon inclusive +1
    assert_eq!(l.active_cycle.carry_forward_minor, 0);
    assert!(l.export_csv_summary().contains("LIQUID_SHIELD"));
    l.assert_invariants().unwrap();
}

#[test]
fn test_property_randomized_1000_ops_invariants() {
    let mut l = setup_rich_ledger();
    l.post_opening_cash("p_open", "h_p_open", "A", 5_000_000, "2026-12-01T08:00:00+07:00").unwrap();
    let vault_before = l.pockets["VAULT"].balance_minor;
    let mut seed: u64 = 0x5EED_CAFE_1234_5678;
    for i in 1..=1000 {
        seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        let op = (seed >> 16) % 5;
        let amt = (((seed >> 24) % 50_000) + 1_000) as i64;
        let k = format!("fuzz_{i}");
        match op {
            0 => {
                let _ = l.post_income(&k, &k, "A", amt, "2026-12-02T09:00:00+07:00", 0);
            }
            1 => {
                let _ = l.post_expense(&k, &k, "A", "OPERATIONAL", amt, "2026-12-02T10:00:00+07:00", false, "Expense:Misc");
            }
            2 => {
                let _ = l.post_reallocate(&k, &k, "UNALLOCATED", "OPERATIONAL", amt, false, "2026-12-02T11:00:00+07:00");
            }
            3 => {
                let _ = l.post_cc_charge(&k, &k, "C1", "OPERATIONAL", amt, "2026-12-02T12:00:00+07:00", "Expense:CC");
            }
            _ => {
                let def = (-l.unfunded_deficit_minor).max(0);
                if def > 0 {
                    let _ = l.post_recover_deficit(&k, &k, "UNALLOCATED", amt.min(def), true, "2026-12-02T13:00:00+07:00");
                }
            }
        }
        assert_eq!(l.pockets["VAULT"].balance_minor, vault_before, "Vault silently debited on step {i}!");
        l.assert_invariants().unwrap();
    }
}

#[test]
fn test_real_postgresql_rls_revoke_concurrency_and_uupdp() {
    let store = PgLedgerStore::new(DEFAULT_APP_PG_URL);
    store.ensure_scope("pg_alpha").expect("PG cluster 127.0.0.1:55432 must be running (bash scripts/pg_cluster.sh verify)");
    store.ensure_scope("pg_beta").unwrap();

    // Negative RLS checks under non-superuser fsr_app
    assert_eq!(store.count_visible_transactions_without_context().unwrap(), 0);
    assert_eq!(store.count_visible_transactions_for_scope("pg_beta", "pg_alpha").unwrap(), 0);

    // 50-thread real PostgreSQL concurrent contention on same owner_scope FOR UPDATE lock
    let store_arc = Arc::new(store);
    let mut handles = Vec::new();
    for i in 0..50 {
        let st = store_arc.clone();
        handles.push(std::thread::spawn(move || {
            let key = format!("conc_k_{i}");
            let h = format!("conc_h_{i}");
            st.commit_balanced_journal_pg("pg_alpha", &key, &h, "INCOME", "bank_1", "Income:Concurrency", 1_000)
        }));
    }
    let mut ok_count = 0;
    for h in handles {
        let res = h.join().unwrap().unwrap();
        assert!(!res.2);
        ok_count += 1;
    }
    assert_eq!(ok_count, 50);

    // Idempotent retry + payload mismatch check
    let retry = store_arc.commit_balanced_journal_pg("pg_alpha", "conc_k_0", "conc_h_0", "INCOME", "bank_1", "Income:Concurrency", 1_000).unwrap();
    assert!(retry.2);
    assert_eq!(
        store_arc.commit_balanced_journal_pg("pg_alpha", "conc_k_0", "WRONG_HASH", "INCOME", "bank_1", "Income:Concurrency", 1_000).unwrap_err().code,
        "IDEMPOTENCY_PAYLOAD_MISMATCH"
    );

    // Checked i128 sum via PG NUMERIC parse
    assert!(store_arc.sum_debits_checked("pg_alpha").unwrap() >= 50_000);

    // Negative append-only REVOKE DELETE check
    assert_eq!(store_arc.attempt_forbidden_mutation("pg_alpha").unwrap_err().status, 403);

    // UU PDP erasure check
    let admin_url = "postgres://postgres@127.0.0.1:55432/fsr_test";
    store_arc.erase_scope_uu_pdp(admin_url, "pg_alpha").unwrap();
    assert_eq!(store_arc.count_visible_transactions_for_scope("pg_alpha", "pg_alpha").unwrap(), 0);
}

#[test]
fn test_auth_sync_rpg_companion_mcp_http_and_p2() {
    // 1. Auth & Sync (`W3-01..W3-05`)
    let mut svc = AuthAndSyncService::new(true);
    svc.verify_login(AuthProvider::GoogleOidc, "https://accounts.google.com", "fsr-client", "n1", "sub1", 100, 500, "ip1").unwrap();
    assert_eq!(svc.link_secondary_identity("u1", true, AuthProvider::EmailOtp, "a@b.id", false).unwrap_err().status, 403);
    svc.link_secondary_identity("u1", true, AuthProvider::EmailOtp, "a@b.id", true).unwrap();
    assert_eq!(svc.remove_identity("u1", AuthProvider::EmailOtp, "a@b.id", true).unwrap_err().code, "LAST_RECOVERY_METHOD");

    svc.issue_refresh_family("fam1", "tok1", 1);
    let _t2 = svc.rotate_refresh_token("fam1", "tok1", "tok2", 5, "dev1").unwrap();
    // Replay tok1 -> immediate family revocation
    assert_eq!(svc.rotate_refresh_token("fam1", "tok1", "tok3", 6, "dev1").unwrap_err().code, "REFRESH_TOKEN_REUSE_FAMILY_REVOKED");
    svc.issue_refresh_family("fam2", "r1", 1);
    assert_eq!(svc.rotate_refresh_token("fam2", "r1", "r2", 35, "dev1").unwrap_err().code, "OFFLINE_TTL_EXPIRED_REAUTH_REQUIRED");

    // Dual staleness & cursor bootstrap
    assert_eq!(AuthAndSyncService::validate_planned_command_precondition(4, 5, "h", "h").unwrap_err().code, "STALE_PREVIEW");
    svc.retained_floor_seq = 100;
    svc.sync_feed.push(FeedEntry { feed_sequence: 100, ledger_version: 50, event_type: "EXPENSE".into(), entity_id: "t50".into() });
    assert_eq!(svc.fetch_changes_or_require_bootstrap(5).unwrap_err().status, 410);
    assert!(svc.record_uu_pdp_erasure("scope_1", true).unwrap().contains("30"));

    // 2. RPG (`W5-01..W5-02`)
    let mut rpg = RpgEngine::new("scope_1");
    assert_eq!(level_for_xp(0), 1);
    assert_eq!(level_for_xp(100), 2);
    // Borrow/Transfer churn/Borrow-to-Vault yield ZERO XP
    assert!(rpg.grant_xp("tx_b", "BORROW", "2026-W50", EvidenceKind::LedgerBacked, 50, 500_000).unwrap().is_none());
    assert!(rpg.grant_xp("tx_sh", "SHIELD_GROWTH", "2026-W50", EvidenceKind::LedgerBacked, 50, 100_000).unwrap().is_none());
    let valid_sh = rpg.grant_xp("tx_sh_ok", "SHIELD_GROWTH", "2026-W50", EvidenceKind::LedgerBacked, 120, 0).unwrap().unwrap();
    assert_eq!(rpg.level, 2);
    rpg.cosmetics.insert("badge_lvl2".into(), CosmeticUnlock { id: "badge_lvl2".into(), origin: "EARNED_XP".into(), required_level: 2, equipped: true });
    rpg.cosmetics.insert("hat_paid".into(), CosmeticUnlock { id: "hat_paid".into(), origin: "INDEPENDENT_PURCHASE".into(), required_level: 1, equipped: true });
    // Revoke invalid award -> OD-05d A recomputes level to 1 & unequips earned badge, leaving paid hat untouched!
    assert_eq!(rpg.revoke_invalid_reward(&valid_sh).unwrap(), 120);
    assert_eq!(rpg.level, 1);
    assert!(!rpg.cosmetics["badge_lvl2"].equipped);
    assert!(rpg.cosmetics["hat_paid"].equipped);
    // Weekly self-report cap 30
    assert!(rpg.grant_xp("sr1", "REFLECTION", "2026-W50", EvidenceKind::SelfReport, 25, 0).unwrap().is_some());
    assert!(rpg.grant_xp("sr2", "REFLECTION", "2026-W50", EvidenceKind::SelfReport, 25, 0).unwrap().is_some());
    assert_eq!(rpg.self_report_by_week["2026-W50"], 30);
    rpg.record_meaningful_day("2026-W50", "2026-12-08");
    rpg.record_meaningful_day("2026-W50", "2026-12-09");
    rpg.record_meaningful_day("2026-W50", "2026-12-10");
    assert_eq!(rpg.rhythm_weeks, 1);
    rpg.advance_quest("q1", QuestStatus::Completed);
    assert_eq!(rpg.add_skill_mastery("BUDGET_ALLOCATION", 60).unwrap(), "PRACTITIONER");

    // 3. Companion, OJK/Medical Abstention, D17 Smoker, LKP & RFC 8707 MCP HTTP Isolation
    let mut led = setup_rich_ledger();
    led.post_opening_cash("co", "hco", "A", 1_000_000, "2026-12-01T08:00:00+07:00").unwrap();
    led.post_reallocate("cr1", "hcr1", "UNALLOCATED", "OPERATIONAL", 500_000, false, "2026-12-01T08:05:00+07:00").unwrap();
    let ind = evaluate_indicators(&led, "2026-12-05", true).unwrap();
    assert_eq!(ind.effective_operational_hp_minor, 500_000);
    assert_eq!(ind.runway_days, 20);
    let ojk = generate_offline_insight(&led, "2026-12-05", "Beli saham atau reksadana apa yang bagus?", true).unwrap();
    assert!(ojk.abstained);
    let med = generate_offline_insight(&led, "2026-12-05", "Apakah ini gangguan mental diagnosis depresi berat?", true).unwrap();
    assert!(med.abstained);
    let smoker = generate_offline_insight(&led, "2026-12-05", "Bagaimana atur uang rokok harian?", true).unwrap();
    assert!(!smoker.abstained);
    assert!(smoker.feasible_options.iter().any(|o| o.contains("bertahap")));
    let sim = simulate_what_if(&led, &SimulationInput { daily_spend_delta_minor: 0, optional_habit_cut_minor: 50_000, extra_debt_payment_minor: 0 });
    assert!(!sim.mutated_ledger);
    let lkp = LocalLifeKnowledgeProfile { persona_notes: "Freelancer".into(), preferred_smoker_rule: Some("gradual".into()), local_only_encrypted: true, server_backup_disclosure: "Not auto server backed".into() };
    assert!(lkp.export_bundle("passphrase123").unwrap().contains("fsr.lkp.v1"));

    // HTTP Server TCP test + RFC 8707 aud=mcp-gateway rejection on /v1/snapshot
    let app = AppState { ledger: Arc::new(Mutex::new(led)), auth_sync: Arc::new(Mutex::new(svc)) };
    let addr = bind_ephemeral_test_server(app);
    let mut s1 = TcpStream::connect(&addr).unwrap();
    s1.write_all(b"GET /v1/snapshot HTTP/1.1\r\nHost: localhost\r\nX-Token-Audience: mcp-gateway\r\n\r\n").unwrap();
    let mut r1 = String::new();
    s1.read_to_string(&mut r1).unwrap();
    assert!(r1.contains("403") && r1.contains("RFC8707_AUDIENCE_ISOLATION"));

    let mut scopes = BTreeSet::new();
    scopes.insert("draft:write".into());
    let mtok = McpToken { audience: "mcp-gateway".into(), scopes, client_label: "Claude".into(), revoked: false };
    let draft = sanitize_mcp_draft(&mtok, "<script>alert(1)</script>Atur [link](https://evil.phish) cicilan aman", &["https://ojk.go.id/edukasi"]).unwrap();
    assert!(!draft.sanitized_text.contains("<script>") && draft.provenance_banner.contains("Draft dari AI Eksternal"));
    assert_eq!(sanitize_mcp_draft(&mtok, "OK", &["https://evil.com"]).unwrap_err().code, "URL_NOT_ALLOWLISTED");
    assert_eq!(AuthAndSyncService::authorize_rest_commands_middleware(&TokenClaims { sub: "1".into(), owner_scope_id: "s".into(), issuer: "i".into(), audience: "fsr-mobile-api".into(), exp_unix: 99, scope: "rw".into(), step_up_verified: true }, "dev1", &BTreeSet::new()).is_ok(), true);

    // 4. P2 Extensions (`W10-01..03`)
    let mut members = BTreeMap::new();
    members.insert("child1".into(), PartyMember { scope_id: "child1".into(), role: PartyRole::Child, approval_limit_minor: 50_000, consent_active: true });
    let party = PartyScope { party_id: "fam_1".into(), members };
    assert_eq!(party.authorize_spend("child1", 80_000, false).unwrap_err().code, "PARTY_LIMIT_APPROVAL_REQUIRED");
    assert!(party.authorize_spend("child1", 80_000, true).is_ok());
    assert_eq!(PartyScope::validate_cross_scope_transfer(CrossScopeMode::LoanReceivable, true, true).unwrap(), "CROSS_SCOPE_RECEIVABLE_LIABILITY_PAIR");
    let mut fx = FxLot { id: "usd1".into(), currency: "USD".into(), remaining_foreign_minor: 300, remaining_base_idr_cost: 4_800_000 };
    assert_eq!(fx.sell_fifo(100, 1_700_000).unwrap(), (1_600_000, 100_000));
    let mut mats = BTreeMap::new();
    mats.insert("GREEN_LEAF".into(), 2);
    assert!(craft_deterministic_badge(&mats, &[("GREEN_LEAF", 2)]).is_ok());
}
