;; Decentralized Sports Betting Protocol
;; A trustless peer-to-pool betting system enabling users to place wagers on sporting events
;; with automated settlement, odds calculation, and transparent payout processing

(define-constant contract-owner tx-sender)

(define-constant ERR-UNAUTHORIZED-ACCESS (err u401))
(define-constant ERR-INVALID-BET-PARAMETERS (err u402))
(define-constant ERR-INSUFFICIENT-FUNDS (err u403))
(define-constant ERR-EVENT-NOT-FOUND (err u404))
(define-constant ERR-EVENT-BETTING-CLOSED (err u405))
(define-constant ERR-BET-NOT-FOUND (err u406))
(define-constant ERR-BET-ALREADY-FINALIZED (err u407))
(define-constant ERR-INVALID-ODDS-FORMAT (err u408))
(define-constant ERR-BET-AMOUNT-BELOW-MINIMUM (err u409))
(define-constant ERR-BET-AMOUNT-EXCEEDS-MAXIMUM (err u410))
(define-constant ERR-BETTING-WINDOW-EXPIRED (err u411))
(define-constant ERR-INVALID-OUTCOME-SELECTION (err u412))
(define-constant ERR-INVALID-STRING-INPUT (err u413))

(define-constant minimum-wager-amount u100000000)
(define-constant maximum-wager-amount u100000000000000)
(define-constant minimum-betting-odds u10000)
(define-constant maximum-betting-odds u1000000)
(define-constant odds-decimal-precision u10000)
(define-constant maximum-user-bets-tracked u1000)
(define-constant maximum-event-outcomes u10)
(define-constant daily-limit-reset-blocks u144)
(define-constant event-id-offset u1000000)

(define-constant bet-status-pending u1)
(define-constant bet-status-winner u2)
(define-constant bet-status-loser u3)
(define-constant bet-status-voided u4)
(define-constant bet-status-refunded u5)

(define-constant event-status-accepting-bets u1)
(define-constant event-status-betting-closed u2)
(define-constant event-status-results-finalized u3)
(define-constant event-status-event-cancelled u4)

(define-data-var next-available-bet-id uint u1)
(define-data-var protocol-active-status bool true)
(define-data-var cumulative-betting-volume uint u0)
(define-data-var cumulative-bets-count uint u0)

(define-map wager-records uint {
    wager-identifier: uint,
    bettor-address: principal,
    sporting-event-id: uint,
    chosen-outcome: uint,
    stake-amount: uint,
    locked-odds: uint,
    maximum-payout: uint,
    current-status: uint,
    placement-timestamp: uint,
    settlement-timestamp: (optional uint),
    final-outcome: (optional uint)
})

(define-map bettor-wager-history principal (list 1000 uint))

(define-map sporting-events uint {
    event-identifier: uint,
    event-description: (string-ascii 128),
    sport-category: (string-ascii 64),
    betting-opens-at: uint,
    betting-closes-at: uint,
    current-status: uint,
    total-wagered: uint,
    available-outcomes: (list 10 (string-ascii 64)),
    winning-outcome: (optional uint),
    event-creator: principal
})

(define-map event-betting-metrics uint {
    total-wagers-placed: uint,
    total-amount-wagered: uint,
    outcome-distribution: (list 10 uint)
})

(define-map bettor-performance-stats principal {
    lifetime-bets-placed: uint,
    lifetime-volume-wagered: uint,
    successful-bets: uint,
    unsuccessful-bets: uint,
    cumulative-winnings: uint
})

(define-map bettor-spending-limits principal {
    maximum-daily-wager: uint,
    current-daily-expenditure: uint,
    limit-reset-timestamp: uint
})

(define-private (verify-contract-ownership)
    (is-eq tx-sender contract-owner))

(define-private (check-protocol-operational)
    (var-get protocol-active-status))

(define-private (retrieve-current-block-height)
    stacks-block-height)

(define-private (compute-potential-winnings (stake-amount uint) (odds-value uint))
    (/ (* stake-amount odds-value) odds-decimal-precision))

(define-private (validate-bettor-address (user-address principal))
    (not (is-eq user-address contract-owner)))

(define-private (validate-string-not-empty (input-string (string-ascii 128)))
    (> (len input-string) u0))

(define-private (validate-sport-type-not-empty (input-string (string-ascii 64)))
    (> (len input-string) u0))

(define-private (validate-status-value (status uint))
    (and (>= status bet-status-pending) (<= status bet-status-refunded)))

(define-private (verify-wager-parameters (event-id uint) (outcome-choice uint) (wager-amount uint) (odds-value uint))
    (and
        (check-protocol-operational)
        (>= wager-amount minimum-wager-amount)
        (<= wager-amount maximum-wager-amount)
        (>= odds-value minimum-betting-odds)
        (<= odds-value maximum-betting-odds)
        (> outcome-choice u0)
        (is-some (map-get? sporting-events event-id))
    ))

(define-private (enforce-daily-spending-limit (bettor-address principal) (wager-amount uint))
    (let (
        (current-limits (default-to 
            {maximum-daily-wager: u10000000000000, current-daily-expenditure: u0, limit-reset-timestamp: u0} 
            (map-get? bettor-spending-limits bettor-address)))
        (current-block (retrieve-current-block-height))
        (needs-reset (> (- current-block (get limit-reset-timestamp current-limits)) daily-limit-reset-blocks))
    )
    (let (
        (adjusted-limits (if needs-reset
            (merge current-limits {current-daily-expenditure: u0, limit-reset-timestamp: current-block})
            current-limits))
        (updated-expenditure (+ (get current-daily-expenditure adjusted-limits) wager-amount))
    )
    (and
        (<= updated-expenditure (get maximum-daily-wager adjusted-limits))
        (begin
            (map-set bettor-spending-limits bettor-address (merge adjusted-limits {current-daily-expenditure: updated-expenditure}))
            true
        )
    ))))

(define-private (confirm-event-accepts-bets (event-id uint))
    (match (map-get? sporting-events event-id)
        event-details (and
            (is-eq (get current-status event-details) event-status-accepting-bets)
            (> (get betting-opens-at event-details) (retrieve-current-block-height))
        )
        false
    ))

(define-private (validate-outcome-choice (event-id uint) (outcome-selection uint))
    (match (map-get? sporting-events event-id)
        event-details (let (
            (outcome-options (get available-outcomes event-details))
            (total-outcomes (len outcome-options))
        )
        (and (> outcome-selection u0) (<= outcome-selection total-outcomes)))
        false
    ))

(define-public (submit-wager (event-id uint) (outcome-selection uint) (stake-amount uint) (odds-value uint))
    (let (
        (wager-id (var-get next-available-bet-id))
        (bettor-address tx-sender)
        (current-block (retrieve-current-block-height))
        (calculated-payout (compute-potential-winnings stake-amount odds-value))
    )
    (asserts! (validate-bettor-address bettor-address) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (verify-wager-parameters event-id outcome-selection stake-amount odds-value) ERR-INVALID-BET-PARAMETERS)
    (asserts! (confirm-event-accepts-bets event-id) ERR-EVENT-BETTING-CLOSED)
    (asserts! (validate-outcome-choice event-id outcome-selection) ERR-INVALID-OUTCOME-SELECTION)
    (asserts! (enforce-daily-spending-limit bettor-address stake-amount) ERR-BET-AMOUNT-EXCEEDS-MAXIMUM)
    
    (map-set wager-records wager-id {
        wager-identifier: wager-id,
        bettor-address: bettor-address,
        sporting-event-id: event-id,
        chosen-outcome: outcome-selection,
        stake-amount: stake-amount,
        locked-odds: odds-value,
        maximum-payout: calculated-payout,
        current-status: bet-status-pending,
        placement-timestamp: current-block,
        settlement-timestamp: none,
        final-outcome: none
    })
    
    (let (
        (existing-bet-list (default-to (list) (map-get? bettor-wager-history bettor-address)))
        (updated-bet-list (unwrap! (as-max-len? (append existing-bet-list wager-id) u1000) ERR-INVALID-BET-PARAMETERS))
    )
    (map-set bettor-wager-history bettor-address updated-bet-list))
    
    (record-bettor-statistics bettor-address stake-amount)
    (record-event-statistics event-id outcome-selection stake-amount)
    
    (var-set next-available-bet-id (+ wager-id u1))
    (var-set cumulative-betting-volume (+ (var-get cumulative-betting-volume) stake-amount))
    (var-set cumulative-bets-count (+ (var-get cumulative-bets-count) u1))
    
    (ok wager-id)
    ))

(define-public (revoke-wager (wager-id uint))
    (let (
        (wager-details (unwrap! (map-get? wager-records wager-id) ERR-BET-NOT-FOUND))
        (bettor-address tx-sender)
    )
    (asserts! (is-eq (get bettor-address wager-details) bettor-address) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get current-status wager-details) bet-status-pending) ERR-BET-ALREADY-FINALIZED)
    
    (let (
        (event-details (unwrap! (map-get? sporting-events (get sporting-event-id wager-details)) ERR-EVENT-NOT-FOUND))
    )
    (asserts! (> (get betting-opens-at event-details) (retrieve-current-block-height)) ERR-BETTING-WINDOW-EXPIRED)
    
    (map-set wager-records wager-id (merge wager-details {
        current-status: bet-status-voided,
        settlement-timestamp: (some (retrieve-current-block-height))
    }))
    
    (ok true)
    )))

(define-read-only (retrieve-wager-information (wager-id uint))
    (map-get? wager-records wager-id))

(define-read-only (retrieve-bettor-wagers (bettor-address principal))
    (let (
        (wager-id-list (default-to (list) (map-get? bettor-wager-history bettor-address)))
    )
    (map retrieve-wager-information wager-id-list)))

(define-read-only (calculate-expected-payout (wager-id uint))
    (match (map-get? wager-records wager-id)
        wager-details (let (
            (stake-amount (get stake-amount wager-details))
            (odds-value (get locked-odds wager-details))
            (wager-status (get current-status wager-details))
        )
        (if (is-eq wager-status bet-status-winner)
            (some (compute-potential-winnings stake-amount odds-value))
            (if (is-eq wager-status bet-status-refunded)
                (some stake-amount)
                (some u0)
            )
        ))
        none
    ))

(define-public (register-sporting-event (event-name (string-ascii 128)) (sport-type (string-ascii 64)) 
                           (start-block uint) (end-block uint) (outcome-options (list 10 (string-ascii 64))))
    (let (
        (event-id (+ (var-get next-available-bet-id) event-id-offset))
        (current-block (retrieve-current-block-height))
        (validated-event-name event-name)
        (validated-sport-type sport-type)
    )
    (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-string-not-empty validated-event-name) ERR-INVALID-STRING-INPUT)
    (asserts! (validate-sport-type-not-empty validated-sport-type) ERR-INVALID-STRING-INPUT)
    (asserts! (> start-block current-block) ERR-INVALID-BET-PARAMETERS)
    (asserts! (> end-block start-block) ERR-INVALID-BET-PARAMETERS)
    (asserts! (> (len outcome-options) u1) ERR-INVALID-BET-PARAMETERS)
    
    (map-set sporting-events event-id {
        event-identifier: event-id,
        event-description: validated-event-name,
        sport-category: validated-sport-type,
        betting-opens-at: start-block,
        betting-closes-at: end-block,
        current-status: event-status-accepting-bets,
        total-wagered: u0,
        available-outcomes: outcome-options,
        winning-outcome: none,
        event-creator: tx-sender
    })
    
    (map-set event-betting-metrics event-id {
        total-wagers-placed: u0,
        total-amount-wagered: u0,
        outcome-distribution: (list u0 u0 u0 u0 u0 u0 u0 u0 u0 u0)
    })
    
    (ok event-id)
    ))

(define-public (terminate-event-betting (event-id uint))
    (let (
        (event-details (unwrap! (map-get? sporting-events event-id) ERR-EVENT-NOT-FOUND))
    )
    (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get current-status event-details) event-status-accepting-bets) ERR-EVENT-BETTING-CLOSED)
    
    (map-set sporting-events event-id (merge event-details {current-status: event-status-betting-closed}))
    (ok true)
    ))

(define-public (finalize-event-outcome (event-id uint) (winning-outcome-id uint))
    (let (
        (event-details (unwrap! (map-get? sporting-events event-id) ERR-EVENT-NOT-FOUND))
    )
    (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get current-status event-details) event-status-betting-closed) ERR-EVENT-NOT-FOUND)
    (asserts! (validate-outcome-choice event-id winning-outcome-id) ERR-INVALID-OUTCOME-SELECTION)
    
    (map-set sporting-events event-id (merge event-details {
        current-status: event-status-results-finalized,
        winning-outcome: (some winning-outcome-id)
    }))
    
    (ok true)
    ))

(define-private (record-bettor-statistics (bettor-address principal) (wager-amount uint))
    (let (
        (existing-stats (default-to 
            {lifetime-bets-placed: u0, lifetime-volume-wagered: u0, successful-bets: u0, unsuccessful-bets: u0, cumulative-winnings: u0}
            (map-get? bettor-performance-stats bettor-address)))
        (updated-stats (merge existing-stats {
            lifetime-bets-placed: (+ (get lifetime-bets-placed existing-stats) u1),
            lifetime-volume-wagered: (+ (get lifetime-volume-wagered existing-stats) wager-amount)
        }))
    )
    (map-set bettor-performance-stats bettor-address updated-stats)
    ))

(define-private (record-event-statistics (event-id uint) (outcome-choice uint) (wager-amount uint))
    (let (
        (existing-metrics (default-to 
            {total-wagers-placed: u0, total-amount-wagered: u0, outcome-distribution: (list u0 u0 u0 u0 u0 u0 u0 u0 u0 u0)}
            (map-get? event-betting-metrics event-id)))
        (updated-metrics (merge existing-metrics {
            total-wagers-placed: (+ (get total-wagers-placed existing-metrics) u1),
            total-amount-wagered: (+ (get total-amount-wagered existing-metrics) wager-amount)
        }))
    )
    (map-set event-betting-metrics event-id updated-metrics)
    ))

(define-read-only (retrieve-event-information (event-id uint))
    (map-get? sporting-events event-id))

(define-read-only (retrieve-event-metrics (event-id uint))
    (map-get? event-betting-metrics event-id))

(define-read-only (retrieve-bettor-statistics (bettor-address principal))
    (map-get? bettor-performance-stats bettor-address))

(define-read-only (retrieve-protocol-statistics)
    {
        total-volume: (var-get cumulative-betting-volume),
        total-bets: (var-get cumulative-bets-count),
        platform-enabled: (var-get protocol-active-status)
    })

(define-read-only (query-active-events)
    (ok "Use event-manager contract for comprehensive event queries"))

(define-public (modify-protocol-status (operational-status bool))
    (begin
        (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
        (var-set protocol-active-status operational-status)
        (ok operational-status)
    ))

(define-public (adjust-wager-status (wager-id uint) (updated-status uint) (outcome-result (optional uint)))
    (let (
        (wager-details (unwrap! (map-get? wager-records wager-id) ERR-BET-NOT-FOUND))
        (validated-wager-id wager-id)
        (validated-bettor-address (get bettor-address wager-details))
        (validated-payout (get maximum-payout wager-details))
    )
    (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-status-value updated-status) ERR-INVALID-BET-PARAMETERS)
    (asserts! (> validated-wager-id u0) ERR-BET-NOT-FOUND)
    
    (map-set wager-records validated-wager-id (merge wager-details {
        current-status: updated-status,
        settlement-timestamp: (some (retrieve-current-block-height)),
        final-outcome: outcome-result
    }))
    
    (if (is-eq updated-status bet-status-winner)
        (increment-bettor-wins validated-bettor-address validated-payout)
        (if (is-eq updated-status bet-status-loser)
            (increment-bettor-losses validated-bettor-address)
            true
        )
    )
    
    (ok true)
    ))

(define-private (increment-bettor-wins (bettor-address principal) (payout-amount uint))
    (let (
        (existing-stats (default-to 
            {lifetime-bets-placed: u0, lifetime-volume-wagered: u0, successful-bets: u0, unsuccessful-bets: u0, cumulative-winnings: u0}
            (map-get? bettor-performance-stats bettor-address)))
        (updated-stats (merge existing-stats {
            successful-bets: (+ (get successful-bets existing-stats) u1),
            cumulative-winnings: (+ (get cumulative-winnings existing-stats) payout-amount)
        }))
    )
    (map-set bettor-performance-stats bettor-address updated-stats)
    ))

(define-private (increment-bettor-losses (bettor-address principal))
    (let (
        (existing-stats (default-to 
            {lifetime-bets-placed: u0, lifetime-volume-wagered: u0, successful-bets: u0, unsuccessful-bets: u0, cumulative-winnings: u0}
            (map-get? bettor-performance-stats bettor-address)))
        (updated-stats (merge existing-stats {
            unsuccessful-bets: (+ (get unsuccessful-bets existing-stats) u1)
        }))
    )
    (map-set bettor-performance-stats bettor-address updated-stats)
    ))

(define-public (emergency-void-wager (wager-id uint))
    (let (
        (wager-details (unwrap! (map-get? wager-records wager-id) ERR-BET-NOT-FOUND))
    )
    (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get current-status wager-details) bet-status-pending) ERR-BET-ALREADY-FINALIZED)
    
    (map-set wager-records wager-id (merge wager-details {
        current-status: bet-status-voided,
        settlement-timestamp: (some (retrieve-current-block-height))
    }))
    
    (ok true)
    ))

(define-public (batch-finalize-wagers (settlement-batch (list 100 {bet-id: uint, status: uint, result: (optional uint)})))
    (begin
        (asserts! (verify-contract-ownership) ERR-UNAUTHORIZED-ACCESS)
        (ok (map process-single-settlement settlement-batch))
    ))

(define-private (process-single-settlement (settlement-record {bet-id: uint, status: uint, result: (optional uint)}))
    (adjust-wager-status (get bet-id settlement-record) (get status settlement-record) (get result settlement-record)))

(begin
    (var-set next-available-bet-id u1)
    (var-set protocol-active-status true)
    (var-set cumulative-betting-volume u0)
    (var-set cumulative-bets-count u0)
)