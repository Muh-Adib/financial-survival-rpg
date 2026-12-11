use domain_ledger::{
    checked_add_i64, checked_sub_i64, checked_sum_i64, parse_json_minor_units,
    parse_pg_numeric_sum_to_i64, validate_asset_quantity_decimal_20_8,
    validate_balanced_atomic_commit, validate_base_currency_p0, AccountClass, AccountRefType,
    DomainError, LedgerPostingInput, PocketPostingInput, PocketTarget, PocketType,
    PostingDirection,
};
use serde_json::json;
use uuid::Uuid;

#[test]
fn currency_and_scalar_precision_checks() {
    assert_eq!(validate_base_currency_p0("IDR"), Ok(()));
    assert!(matches!(
        validate_base_currency_p0("USD"),
        Err(DomainError::UnsupportedCurrency(_))
    ));

    // Lossless JSON boundary checks (exceeds JS 2^53 - 1)
    assert_eq!(
        parse_json_minor_units(&json!("9007199254740993")),
        Ok(9_007_199_254_740_993)
    );
    assert_eq!(
        parse_json_minor_units(&json!("-9007199254740993")),
        Ok(-9_007_199_254_740_993)
    );
    assert_eq!(
        parse_json_minor_units(&json!(i64::MAX.to_string())),
        Ok(i64::MAX)
    );
    assert_eq!(
        parse_json_minor_units(&json!(i64::MIN.to_string())),
        Ok(i64::MIN)
    );
    assert_eq!(parse_json_minor_units(&json!(50_000)), Ok(50_000));

    // Reject overflow, float, bool, leading zeros, fractional strings
    assert!(matches!(
        parse_json_minor_units(&json!("9223372036854775808")),
        Err(DomainError::ArithmeticOverflow)
    ));
    assert!(matches!(
        parse_json_minor_units(&json!("-9223372036854775809")),
        Err(DomainError::ArithmeticOverflow)
    ));
    assert!(matches!(
        parse_json_minor_units(&json!(12.5)),
        Err(DomainError::FloatOrBoolRejected)
    ));
    assert!(matches!(
        parse_json_minor_units(&json!(true)),
        Err(DomainError::FloatOrBoolRejected)
    ));
    assert!(matches!(
        parse_json_minor_units(&json!("007")),
        Err(DomainError::InvalidAmount(_))
    ));
    assert!(matches!(
        parse_json_minor_units(&json!("100.50")),
        Err(DomainError::InvalidAmount(_))
    ));
}

#[test]
fn checked_i128_arithmetic_and_pg_numeric_aggregation() {
    assert_eq!(
        checked_add_i64(i64::MAX, 1),
        Err(DomainError::ArithmeticOverflow)
    );
    assert_eq!(
        checked_sub_i64(i64::MIN, 1),
        Err(DomainError::ArithmeticOverflow)
    );
    assert_eq!(
        checked_sum_i64([i64::MAX, i64::MAX]),
        Err(DomainError::ArithmeticOverflow)
    );
    assert_eq!(checked_sum_i64([i64::MAX, 10, -10]), Ok(i64::MAX));
    assert_eq!(
        parse_pg_numeric_sum_to_i64("9007199254740993"),
        Ok(9_007_199_254_740_993)
    );
    assert_eq!(
        parse_pg_numeric_sum_to_i64("9223372036854775808"),
        Err(DomainError::ArithmeticOverflow)
    );
    assert!(matches!(
        parse_pg_numeric_sum_to_i64("123.45"),
        Err(DomainError::InvalidAmount(_))
    ));
}

#[test]
fn asset_quantity_decimal_20_8_validation() {
    assert_eq!(validate_asset_quantity_decimal_20_8("0.00000001"), Ok(()));
    assert_eq!(
        validate_asset_quantity_decimal_20_8("999999999999.12345678"),
        Ok(())
    );
    assert!(validate_asset_quantity_decimal_20_8("0").is_err());
    assert!(validate_asset_quantity_decimal_20_8("-1.0").is_err());
    assert!(validate_asset_quantity_decimal_20_8("1.123456789").is_err());
    assert!(validate_asset_quantity_decimal_20_8("1234567890123.0").is_err());
}

#[test]
fn balanced_ledger_and_protected_pocket_invariants() {
    let scope_a = Uuid::new_v4();
    let scope_b = Uuid::new_v4();
    let cash_id = Uuid::new_v4();
    let op_pocket = Uuid::new_v4();
    let vault_pocket = Uuid::new_v4();

    // Valid F03 cash expense: Dr Expense 50k / Cr Cash 50k; Op -50k
    let valid_ledger = vec![
        LedgerPostingInput {
            owner_scope_id: scope_a,
            account_ref_type: AccountRefType::Expense,
            account_ref_id: "Expense:Food".to_string(),
            financial_account_id: None,
            account_class: None,
            direction: PostingDirection::Debit,
            amount_minor: 50_000,
            currency_code: "IDR".to_string(),
        },
        LedgerPostingInput {
            owner_scope_id: scope_a,
            account_ref_type: AccountRefType::FinancialAccount,
            account_ref_id: cash_id.to_string(),
            financial_account_id: Some(cash_id),
            account_class: Some(AccountClass::OnBudgetLiquid),
            direction: PostingDirection::Credit,
            amount_minor: 50_000,
            currency_code: "IDR".to_string(),
        },
    ];
    let valid_pocket = vec![PocketPostingInput {
        owner_scope_id: scope_a,
        target: PocketTarget::VirtualPocket {
            pocket_id: op_pocket,
            pocket_type: PocketType::Operational,
            current_balance_minor: 100_000,
            explicit_consent: false,
        },
        delta_minor: -50_000,
    }];

    let res = validate_balanced_atomic_commit(scope_a, "IDR", 0, &valid_ledger, &valid_pocket)
        .expect("balanced F03 should pass");
    assert_eq!(res.total_debit_minor, 50_000);
    assert_eq!(res.net_liquid_delta_minor, -50_000);

    // Protected Vault debit without explicit consent MUST fail
    let vault_debit = vec![PocketPostingInput {
        owner_scope_id: scope_a,
        target: PocketTarget::VirtualPocket {
            pocket_id: vault_pocket,
            pocket_type: PocketType::Vault,
            current_balance_minor: 500_000,
            explicit_consent: false,
        },
        delta_minor: -50_000,
    }];
    assert!(matches!(
        validate_balanced_atomic_commit(scope_a, "IDR", 0, &valid_ledger, &vault_debit),
        Err(DomainError::ProtectedPocketConsentRequired { .. })
    ));

    // Cross-scope posting MUST fail
    let mut cross_scope_ledger = valid_ledger.clone();
    cross_scope_ledger[1].owner_scope_id = scope_b;
    assert!(matches!(
        validate_balanced_atomic_commit(scope_a, "IDR", 0, &cross_scope_ledger, &valid_pocket),
        Err(DomainError::CrossScopeReference { .. })
    ));
}
