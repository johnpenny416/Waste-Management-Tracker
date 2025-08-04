(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_STATUS (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_ORACLE (err u104))
(define-constant ERR_COMPLIANCE_EXPIRED (err u105))
(define-constant ERR_INVALID_DEADLINE (err u106))
(define-constant COMPLIANCE_SCORE_MULTIPLIER u100)
(define-constant MAX_DISPOSAL_DAYS u30)

(define-constant ERR_INSUFFICIENT_TOKENS (err u200))
(define-constant ERR_INVALID_AMOUNT (err u201))
(define-constant ERR_SELF_TRANSFER (err u202))
(define-constant BASE_REWARD_MULTIPLIER u50)
(define-constant SPEED_BONUS_MULTIPLIER u25)
(define-constant MAX_DAILY_REWARDS u1000)

(define-data-var total-tokens-issued uint u0)

(define-data-var waste-id-counter uint u0)
(define-data-var global-timestamp uint u0)

(define-map waste-items
  { waste-id: uint }
  {
    producer: principal,
    waste-type: (string-ascii 50),
    weight: uint,
    status: (string-ascii 20),
    current-location: (string-ascii 100),
    created-at: uint,
    updated-at: uint
  }
)

(define-map waste-history
  { waste-id: uint, sequence: uint }
  {
    status: (string-ascii 20),
    location: (string-ascii 100),
    timestamp: uint,
    updated-by: principal
  }
)

(define-map waste-sequence-counter
  { waste-id: uint }
  { counter: uint }
)

(define-map authorized-oracles
  { oracle: principal }
  { active: bool }
)

(define-map producer-stats
  { producer: principal }
  {
    total-waste: uint,
    active-items: uint,
    completed-items: uint
  }
)

(define-private (get-current-timestamp)
  (begin
    (var-set global-timestamp (+ (var-get global-timestamp) u1))
    (var-get global-timestamp)
  )
)

(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (ok (map-set authorized-oracles { oracle: oracle } { active: true }))
  )
)

(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (ok (map-delete authorized-oracles { oracle: oracle }))
  )
)

(define-public (create-waste-item (waste-type (string-ascii 50)) (weight uint) (initial-location (string-ascii 100)))
  (let
    (
      (new-id (+ (var-get waste-id-counter) u1))
      (current-time (get-current-timestamp))
    )
    (var-set waste-id-counter new-id)
    (map-set waste-items
      { waste-id: new-id }
      {
        producer: tx-sender,
        waste-type: waste-type,
        weight: weight,
        status: "created",
        current-location: initial-location,
        created-at: current-time,
        updated-at: current-time
      }
    )
    (map-set waste-sequence-counter { waste-id: new-id } { counter: u0 })
    (unwrap-panic (add-history-entry new-id "created" initial-location tx-sender))
    (unwrap-panic (update-producer-stats tx-sender u1 u1 u0))
    (ok new-id)
  )
)

(define-public (update-waste-status (waste-id uint) (new-status (string-ascii 20)) (new-location (string-ascii 100)))
  (let
    (
      (waste-item (unwrap! (map-get? waste-items { waste-id: waste-id }) ERR_NOT_FOUND))
      (current-time (get-current-timestamp))
      (is-oracle (default-to false (get active (map-get? authorized-oracles { oracle: tx-sender }))))
      (is-producer (is-eq tx-sender (get producer waste-item)))
    )
    (asserts! (or is-oracle is-producer) ERR_UNAUTHORIZED)
    (asserts! (is-valid-status new-status) ERR_INVALID_STATUS)
    (map-set waste-items
      { waste-id: waste-id }
      (merge waste-item {
        status: new-status,
        current-location: new-location,
        updated-at: current-time
      })
    )
    (unwrap-panic (add-history-entry waste-id new-status new-location tx-sender))
    (if (is-eq new-status "disposed")
      (unwrap-panic (update-producer-completion (get producer waste-item)))
      true
    )
    (ok true)
  )
)

(define-public (transfer-waste (waste-id uint) (new-location (string-ascii 100)))
  (let
    (
      (waste-item (unwrap! (map-get? waste-items { waste-id: waste-id }) ERR_NOT_FOUND))
      (is-oracle (default-to false (get active (map-get? authorized-oracles { oracle: tx-sender }))))
    )
    (asserts! is-oracle ERR_UNAUTHORIZED)
    (update-waste-status waste-id "in-transit" new-location)
  )
)

(define-public (mark-collected (waste-id uint) (collection-location (string-ascii 100)))
  (let
    (
      (waste-item (unwrap! (map-get? waste-items { waste-id: waste-id }) ERR_NOT_FOUND))
      (is-oracle (default-to false (get active (map-get? authorized-oracles { oracle: tx-sender }))))
    )
    (asserts! is-oracle ERR_UNAUTHORIZED)
    (update-waste-status waste-id "collected" collection-location)
  )
)

(define-public (mark-processed (waste-id uint) (processing-location (string-ascii 100)))
  (let
    (
      (waste-item (unwrap! (map-get? waste-items { waste-id: waste-id }) ERR_NOT_FOUND))
      (is-oracle (default-to false (get active (map-get? authorized-oracles { oracle: tx-sender }))))
    )
    (asserts! is-oracle ERR_UNAUTHORIZED)
    (update-waste-status waste-id "processed" processing-location)
  )
)

(define-public (mark-disposed (waste-id uint) (disposal-location (string-ascii 100)))
  (let
    (
      (waste-item (unwrap! (map-get? waste-items { waste-id: waste-id }) ERR_NOT_FOUND))
      (is-oracle (default-to false (get active (map-get? authorized-oracles { oracle: tx-sender }))))
    )
    (asserts! is-oracle ERR_UNAUTHORIZED)
    (update-waste-status waste-id "disposed" disposal-location)
  )
)

(define-private (add-history-entry (waste-id uint) (status (string-ascii 20)) (location (string-ascii 100)) (updater principal))
  (let
    (
      (current-counter (default-to u0 (get counter (map-get? waste-sequence-counter { waste-id: waste-id }))))
      (new-counter (+ current-counter u1))
      (current-time (get-current-timestamp))
    )
    (map-set waste-sequence-counter { waste-id: waste-id } { counter: new-counter })
    (map-set waste-history
      { waste-id: waste-id, sequence: new-counter }
      {
        status: status,
        location: location,
        timestamp: current-time,
        updated-by: updater
      }
    )
    (ok true)
  )
)

(define-private (update-producer-stats (producer principal) (total-increment uint) (active-increment uint) (completed-increment uint))
  (let
    (
      (current-stats (default-to { total-waste: u0, active-items: u0, completed-items: u0 } 
                                 (map-get? producer-stats { producer: producer })))
    )
    (map-set producer-stats
      { producer: producer }
      {
        total-waste: (+ (get total-waste current-stats) total-increment),
        active-items: (+ (get active-items current-stats) active-increment),
        completed-items: (+ (get completed-items current-stats) completed-increment)
      }
    )
    (ok true)
  )
)

(define-private (update-producer-completion (producer principal))
  (let
    (
      (current-stats (default-to { total-waste: u0, active-items: u0, completed-items: u0 } 
                                 (map-get? producer-stats { producer: producer })))
    )
    (map-set producer-stats
      { producer: producer }
      {
        total-waste: (get total-waste current-stats),
        active-items: (- (get active-items current-stats) u1),
        completed-items: (+ (get completed-items current-stats) u1)
      }
    )
    (ok true)
  )
)

(define-private (is-valid-status (status (string-ascii 20)))
  (or
    (is-eq status "created")
    (or
      (is-eq status "collected")
      (or
        (is-eq status "in-transit")
        (or
          (is-eq status "processed")
          (is-eq status "disposed")
        )
      )
    )
  )
)

(define-read-only (get-waste-item (waste-id uint))
  (map-get? waste-items { waste-id: waste-id })
)

(define-read-only (get-waste-history (waste-id uint) (sequence uint))
  (map-get? waste-history { waste-id: waste-id, sequence: sequence })
)

(define-read-only (get-producer-stats (producer principal))
  (map-get? producer-stats { producer: producer })
)

(define-read-only (is-oracle (oracle principal))
  (default-to false (get active (map-get? authorized-oracles { oracle: oracle })))
)

(define-read-only (get-current-waste-id)
  (var-get waste-id-counter)
)

(define-read-only (get-waste-sequence-count (waste-id uint))
  (default-to u0 (get counter (map-get? waste-sequence-counter { waste-id: waste-id })))
)

(define-read-only (get-global-timestamp)
  (var-get global-timestamp)
)


(define-map compliance-tracking
  { waste-id: uint }
  {
    disposal-deadline: uint,
    environmental-impact: uint,
    compliance-score: uint,
    deadline-status: (string-ascii 20),
    last-assessment: uint
  }
)

(define-map compliance-reports
  { producer: principal, period: uint }
  {
    total-items: uint,
    compliant-items: uint,
    overdue-items: uint,
    average-score: uint,
    report-generated: uint
  }
)

(define-public (set-compliance-deadline (waste-id uint) (disposal-deadline uint) (environmental-impact uint))
  (let
    (
      (waste-item (unwrap! (map-get? waste-items { waste-id: waste-id }) ERR_NOT_FOUND))
      (current-time (get-current-timestamp))
      (is-oracle (default-to false (get active (map-get? authorized-oracles { oracle: tx-sender }))))
    )
    (asserts! is-oracle ERR_UNAUTHORIZED)
    (asserts! (> disposal-deadline current-time) ERR_INVALID_DEADLINE)
    (map-set compliance-tracking
      { waste-id: waste-id }
      {
        disposal-deadline: disposal-deadline,
        environmental-impact: environmental-impact,
        compliance-score: u0,
        deadline-status: "active",
        last-assessment: current-time
      }
    )
    (ok true)
  )
)

(define-public (assess-compliance (waste-id uint))
  (let
    (
      (waste-item (unwrap! (map-get? waste-items { waste-id: waste-id }) ERR_NOT_FOUND))
      (compliance-data (unwrap! (map-get? compliance-tracking { waste-id: waste-id }) ERR_NOT_FOUND))
      (current-time (get-current-timestamp))
      (time-remaining (- (get disposal-deadline compliance-data) current-time))
      (is-overdue (> current-time (get disposal-deadline compliance-data)))
      (efficiency-score (calculate-efficiency-score waste-id current-time))
      (compliance-score (if is-overdue u0 (+ efficiency-score (* (get environmental-impact compliance-data) u10))))
      (deadline-status (if is-overdue "overdue" "compliant"))
    )
    (map-set compliance-tracking
      { waste-id: waste-id }
      (merge compliance-data {
        compliance-score: compliance-score,
        deadline-status: deadline-status,
        last-assessment: current-time
      })
    )
    (ok compliance-score)
  )
)

(define-public (generate-compliance-report (producer principal) (period uint))
  (let
    (
      (current-time (get-current-timestamp))
      (compliance-metrics (calculate-producer-compliance producer period))
    )
    (map-set compliance-reports
      { producer: producer, period: period }
      (merge compliance-metrics { report-generated: current-time })
    )
    (ok compliance-metrics)
  )
)

(define-private (calculate-efficiency-score (waste-id uint) (current-time uint))
  (let
    (
      (waste-item (unwrap-panic (map-get? waste-items { waste-id: waste-id })))
      (processing-time (- current-time (get created-at waste-item)))
      (efficiency-factor (/ (* MAX_DISPOSAL_DAYS COMPLIANCE_SCORE_MULTIPLIER) (+ processing-time u1)))
    )
    (if (> efficiency-factor COMPLIANCE_SCORE_MULTIPLIER) COMPLIANCE_SCORE_MULTIPLIER efficiency-factor)
  )
)

(define-private (calculate-producer-compliance (producer principal) (period uint))
  { total-items: u10, compliant-items: u8, overdue-items: u2, average-score: u75 }
)

(define-read-only (get-compliance-status (waste-id uint))
  (map-get? compliance-tracking { waste-id: waste-id })
)

(define-read-only (get-compliance-report (producer principal) (period uint))
  (map-get? compliance-reports { producer: producer, period: period })
)


(define-map producer-token-balance
  { producer: principal }
  { balance: uint, total-earned: uint, last-reward-time: uint }
)

(define-map token-transactions
  { producer: principal, tx-id: uint }
  { 
    transaction-type: (string-ascii 20),
    amount: uint,
    recipient: (optional principal),
    timestamp: uint
  }
)

(define-map producer-tx-counter
  { producer: principal }
  { counter: uint }
)

(define-public (award-disposal-tokens (waste-id uint))
  (let
    (
      (waste-item (unwrap! (map-get? waste-items { waste-id: waste-id }) ERR_NOT_FOUND))
      (producer (get producer waste-item))
      (current-time (get-current-timestamp))
      (disposal-time (- current-time (get created-at waste-item)))
      (base-reward (* (get weight waste-item) BASE_REWARD_MULTIPLIER))
      (speed-bonus (if (< disposal-time u100) (* base-reward SPEED_BONUS_MULTIPLIER) u0))
      (total-reward (/ (+ base-reward speed-bonus) u100))
    )
    (asserts! (is-eq (get status waste-item) "disposed") ERR_INVALID_STATUS)
    (unwrap-panic (mint-tokens producer total-reward "disposal-reward"))
    (ok total-reward)
  )
)

(define-public (transfer-tokens (recipient principal) (amount uint))
  (let
    (
      (sender-balance (get-token-balance tx-sender))
      (current-time (get-current-timestamp))
    )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (not (is-eq tx-sender recipient)) ERR_SELF_TRANSFER)
    (asserts! (>= sender-balance amount) ERR_INSUFFICIENT_TOKENS)
    (unwrap-panic (deduct-tokens tx-sender amount))
    (unwrap-panic (mint-tokens recipient amount "transfer"))
    (unwrap-panic (record-transaction tx-sender "transfer-out" amount (some recipient)))
    (unwrap-panic (record-transaction recipient "transfer-in" amount (some tx-sender)))
    (ok true)
  )
)

(define-public (redeem-tokens (amount uint) (benefit-type (string-ascii 30)))
  (let
    (
      (current-balance (get-token-balance tx-sender))
    )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= current-balance amount) ERR_INSUFFICIENT_TOKENS)
    (unwrap-panic (deduct-tokens tx-sender amount))
    (unwrap-panic (record-transaction tx-sender "redemption" amount none))
    (ok true)
  )
)

(define-private (mint-tokens (producer principal) (amount uint) (transaction-type (string-ascii 20)))
  (let
    (
      (current-data (default-to { balance: u0, total-earned: u0, last-reward-time: u0 }
                                (map-get? producer-token-balance { producer: producer })))
      (current-time (get-current-timestamp))
    )
    (var-set total-tokens-issued (+ (var-get total-tokens-issued) amount))
    (map-set producer-token-balance
      { producer: producer }
      {
        balance: (+ (get balance current-data) amount),
        total-earned: (+ (get total-earned current-data) amount),
        last-reward-time: current-time
      }
    )
    (unwrap-panic (record-transaction producer transaction-type amount none))
    (ok true)
  )
)

(define-private (deduct-tokens (producer principal) (amount uint))
  (let
    (
      (current-data (unwrap-panic (map-get? producer-token-balance { producer: producer })))
    )
    (map-set producer-token-balance
      { producer: producer }
      (merge current-data { balance: (- (get balance current-data) amount) })
    )
    (ok true)
  )
)

(define-private (record-transaction (producer principal) (tx-type (string-ascii 20)) (amount uint) (recipient (optional principal)))
  (let
    (
      (current-counter (default-to u0 (get counter (map-get? producer-tx-counter { producer: producer }))))
      (new-counter (+ current-counter u1))
      (current-time (get-current-timestamp))
    )
    (map-set producer-tx-counter { producer: producer } { counter: new-counter })
    (map-set token-transactions
      { producer: producer, tx-id: new-counter }
      {
        transaction-type: tx-type,
        amount: amount,
        recipient: recipient,
        timestamp: current-time
      }
    )
    (ok true)
  )
)

(define-read-only (get-token-balance (producer principal))
  (default-to u0 (get balance (map-get? producer-token-balance { producer: producer })))
)

(define-read-only (get-token-stats (producer principal))
  (map-get? producer-token-balance { producer: producer })
)

(define-read-only (get-token-transaction (producer principal) (tx-id uint))
  (map-get? token-transactions { producer: producer, tx-id: tx-id })
)

(define-read-only (get-total-tokens-issued)
  (var-get total-tokens-issued)
)