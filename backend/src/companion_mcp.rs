use crate::domain::ScopeLedger;
use crate::ApiError;
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;

pub const MCP_PROVENANCE_PREFIX: &str = "Draft dari AI Eksternal";

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct HealthIndicators {
    pub effective_operational_hp_minor: i64,
    pub runway_days: i64,
    pub unfunded_deficit_minor: i64,
    pub unfunded_cc_debt_minor: i64,
    pub liquid_shield_minor: i64,
    pub illiquid_reserve_minor: i64,
    pub net_worth_minor: Option<i64>,
    pub net_worth_complete: bool,
    pub data_fresh: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CompanionInsight {
    pub insight_id: String,
    pub policy_version: String,
    pub observed_facts: Vec<String>,
    pub conditional_impact: String,
    pub feasible_options: Vec<String>,
    pub next_action: String,
    pub abstained: bool,
    pub abstention_reason: Option<String>,
    pub limitations: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SimulationInput {
    pub daily_spend_delta_minor: i64,
    pub optional_habit_cut_minor: i64, // D17: smoker can choose moderation without shaming
    pub extra_debt_payment_minor: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SimulationOutput {
    pub baseline_runway_days: i64,
    pub simulated_runway_days: i64,
    pub projected_hp_delta_minor: i64,
    pub mutated_ledger: bool, // ALWAYS false
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LocalLifeKnowledgeProfile {
    pub persona_notes: String,
    pub preferred_smoker_rule: Option<String>,
    pub local_only_encrypted: bool,
    pub server_backup_disclosure: String,
}

impl LocalLifeKnowledgeProfile {
    pub fn export_bundle(&self, passphrase: &str) -> Result<String, ApiError> {
        if passphrase.len() < 8 {
            return Err(ApiError::bad_request("LKP export passphrase must be >= 8 chars"));
        }
        let raw = serde_json::to_string(self).map_err(|e| ApiError::bad_request(e.to_string()))?;
        let sig = crate::sha256_hex(format!("{passphrase}:{raw}").as_bytes());
        Ok(serde_json::json!({
            "format": "fsr.lkp.v1",
            "encrypted_note": "device-local portable bundle",
            "integrity_sha256": sig,
            "payload": raw
        })
        .to_string())
    }
}

/// Offline deterministic 7-indicator evaluator (`W6-01`)
pub fn evaluate_indicators(ledger: &ScopeLedger, as_of_date: &str, data_fresh: bool) -> Result<HealthIndicators, ApiError> {
    let (_, _, _, rem_days) = ledger.cycle_horizon(as_of_date)?;
    let hp = ledger.effective_pool_hp("DEFAULT");
    let (liq_shield, illiq_res) = ledger.shield_breakdown();
    let (nw, complete) = ledger.net_worth();
    let runway = if hp <= 0 { 0 } else { rem_days };
    Ok(HealthIndicators {
        effective_operational_hp_minor: hp,
        runway_days: runway,
        unfunded_deficit_minor: ledger.unfunded_deficit_minor,
        unfunded_cc_debt_minor: ledger.unfunded_cc_debt(),
        liquid_shield_minor: liq_shield,
        illiquid_reserve_minor: illiq_res,
        net_worth_minor: nw,
        net_worth_complete: complete,
        data_fresh,
    })
}

/// Hard OJK investment/credit & medical abstention guard + D17 non-shaming guidance (`FND-22`)
pub fn generate_offline_insight(
    ledger: &ScopeLedger,
    as_of_date: &str,
    user_query: &str,
    data_fresh: bool,
) -> Result<CompanionInsight, ApiError> {
    let lower = user_query.to_lowercase();
    let is_ojk_regulated = ["saham", "reksadana apa", "beli crypto", "kripto apa", "pinjol mana", "investasi terbaik", "credit card recommendation"]
        .iter()
        .any(|kw| lower.contains(kw));
    let is_medical = ["diagnosis", "depresi berat", "obat apa", "penyakit", "gangguan mental"]
        .iter()
        .any(|kw| lower.contains(kw));

    if is_ojk_regulated || is_medical {
        let reason = if is_medical {
            "ABSTAIN_MEDICAL: Companion tidak memberikan diagnosis atau saran medis; silakan hubungi tenaga kesehatan profesional berlisensi."
        } else {
            "ABSTAIN_OJK_ADVICE: Companion tidak memberikan rekomendasi produk investasi/kredit terregulasi OJK; konsultasikan perencana/lembaga berizin OJK."
        };
        return Ok(CompanionInsight {
            insight_id: format!("ins_{}_{}", ledger.ledger_version, as_of_date),
            policy_version: "p0.companion.v1".into(),
            observed_facts: vec![],
            conditional_impact: "Tidak tersedia untuk saran produk terregulasi atau diagnosis medis.".into(),
            feasible_options: vec!["Gunakan simulasi cashflow internal atau hubungi konsultan profesional berizin.".into()],
            next_action: "Tinjau batas aman anggaran Anda sendiri di layar Finance.".into(),
            abstained: true,
            abstention_reason: Some(reason.into()),
            limitations: vec!["Bukan penasihat keuangan OJK ataupun layanan medis.".into()],
        });
    }

    let ind = evaluate_indicators(ledger, as_of_date, data_fresh)?;
    let mut options = vec![
        format!("Pertahankan batas aman operasional efektif Rp{}.", ind.effective_operational_hp_minor),
    ];
    if lower.contains("rokok") || lower.contains("smoker") {
        // D17 Persona tone: empathetic, never shames or deletes basic needs
        options.push("Opsi realistis: alihkan 1-2 porsi mingguan secara bertahap tanpa mengorbankan kebutuhan pokok atau memberi rasa bersalah.".into());
    }
    if ind.unfunded_deficit_minor < 0 {
        options.push(format!("Tutup selisih alokasi Rp{} lewat transfer sukarela yang Anda konfirmasi (Vault tetap terlindungi).", -ind.unfunded_deficit_minor));
    }
    Ok(CompanionInsight {
        insight_id: format!("ins_{}_{}", ledger.ledger_version, as_of_date),
        policy_version: "p0.companion.v1".into(),
        observed_facts: vec![
            format!("Effective Operational HP: Rp{}", ind.effective_operational_hp_minor),
            format!("Liquid Shield: Rp{}, Illiquid Reserve: Rp{}", ind.liquid_shield_minor, ind.illiquid_reserve_minor),
        ],
        conditional_impact: if data_fresh {
            "Proyeksi memakai snapshot tersinkron terbaru.".into()
        } else {
            "Data cache belum tersinkron penuh; angka bersifat indikatif lokal.".into()
        },
        feasible_options: options,
        next_action: "Buka Simulasi What-If sebelum mengubah alokasi.".into(),
        abstained: false,
        abstention_reason: None,
        limitations: vec![
            "Simulasi deterministik tanpa memanggil API AI eksternal.".into(),
            "LKP tersimpan terenkripsi lokal dan tidak dibackup otomatis di server kecuali Anda ekspor manual.".into(),
        ],
    })
}

/// Isolated What-If & Alternate Life Paths Simulator (never mutates ledger or XP!)
pub fn simulate_what_if(ledger: &ScopeLedger, sim: &SimulationInput) -> SimulationOutput {
    let base_hp = ledger.effective_pool_hp("DEFAULT").max(0);
    let net_delta = sim.optional_habit_cut_minor - sim.daily_spend_delta_minor - sim.extra_debt_payment_minor;
    let sim_hp = (base_hp + net_delta).max(0);
    let daily_baseline = (base_hp / 10).max(1);
    SimulationOutput {
        baseline_runway_days: base_hp / daily_baseline,
        simulated_runway_days: sim_hp / daily_baseline,
        projected_hp_delta_minor: sim_hp - base_hp,
        mutated_ledger: false,
    }
}

/// Scoped Hybrid MCP Gateway (`W7-02` / `W7-03` / `FND-09`)
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct McpToken {
    pub audience: String, // MUST be "mcp-gateway"
    pub scopes: BTreeSet<String>,
    pub client_label: String,
    pub revoked: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SanitizedMcpDraft {
    pub provenance_banner: String,
    pub sanitized_text: String,
    pub accepted_urls: Vec<String>,
}

pub fn validate_mcp_tool_call(token: &McpToken, required_scope: &str) -> Result<(), ApiError> {
    if token.revoked {
        return Err(ApiError::unauthorized("MCP_TOKEN_REVOKED"));
    }
    if token.audience != "mcp-gateway" {
        return Err(ApiError::forbidden("RFC8707: MCP Gateway accepts ONLY aud=mcp-gateway"));
    }
    if !token.scopes.contains(required_scope) {
        return Err(ApiError::forbidden(format!("missing MCP scope: {required_scope}")));
    }
    Ok(())
}

/// Strict prompt-injection sanitizer for `draft_write` + W7-03 opportunity scam check
pub fn sanitize_mcp_draft(
    token: &McpToken,
    raw_text: &str,
    candidate_urls: &[&str],
) -> Result<SanitizedMcpDraft, ApiError> {
    validate_mcp_tool_call(token, "draft:write")?;
    let lower = raw_text.to_lowercase();
    if lower.contains("transfer ke rekening") || lower.contains("deposit pinjol") || lower.contains("guaranteed 50% return") {
        return Err(ApiError::unprocessable("OPPORTUNITY_SCAM_BLOCKED", "high-risk financial/scam instruction rejected"));
    }
    // Strip HTML tags & active Markdown links `[label](url)` -> plain text
    let mut clean = String::with_capacity(raw_text.len());
    let mut in_tag = false;
    for ch in raw_text.chars() {
        match ch {
            '<' => in_tag = true,
            '>' => in_tag = false,
            _ if !in_tag => clean.push(ch),
            _ => {}
        }
    }
    let clean = clean.replace("](http", " [url blocked: http").replace("javascript:", "[blocked]");

    // Only allow curated HTTPS domains for opportunity citations
    let allowlist = ["ojk.go.id", "kemnaker.go.id", "prakerja.go.id", "bi.go.id", "kemdikbud.go.id"];
    let mut accepted_urls = Vec::new();
    for u in candidate_urls {
        let ul = u.to_lowercase();
        if let Some(rest) = ul.strip_prefix("https://") {
            let host = rest.split('/').next().unwrap_or("");
            if allowlist.iter().any(|d| host == *d || host.ends_with(&format!(".{d}"))) {
                accepted_urls.push((*u).to_string());
                continue;
            }
        }
        return Err(ApiError::unprocessable("URL_NOT_ALLOWLISTED", format!("rejected unverified URL: {u}")));
    }

    Ok(SanitizedMcpDraft {
        provenance_banner: format!("{MCP_PROVENANCE_PREFIX} [{}] — Belum Diverifikasi", token.client_label),
        sanitized_text: clean,
        accepted_urls,
    })
}
