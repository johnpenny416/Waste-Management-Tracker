(define-constant ERR_UNAUTHORIZED (err u400))
(define-constant ERR_DISPUTE_NOT_FOUND (err u401))
(define-constant ERR_ALREADY_RESOLVED (err u402))
(define-constant ERR_INVALID_WASTE_ID (err u403))
(define-constant ERR_NO_EVIDENCE (err u404))
(define-constant ERR_INVALID_RESOLUTION (err u405))

(define-data-var dispute-counter uint u0)
(define-data-var arbiter-principal principal tx-sender)

(define-map waste-disputes
  { dispute-id: uint }
  {
    waste-id: uint,
    filed-by: principal,
    disputed-oracle: principal,
    dispute-type: (string-ascii 30),
    evidence: (string-ascii 200),
    filed-at: uint,
    status: (string-ascii 20),
    resolved-at: (optional uint),
    resolution: (optional (string-ascii 200)),
    resolved-by: (optional principal)
  }
)

(define-map oracle-dispute-score
  { oracle: principal }
  { total-disputes: uint, resolved-against: uint, accuracy-score: uint }
)

(define-map waste-dispute-index
  { waste-id: uint }
  { dispute-ids: (list 10 uint) }
)

(define-map producer-dispute-history
  { producer: principal }
  { filed-disputes: uint, won-disputes: uint, lost-disputes: uint }
)

(define-public (file-dispute 
  (waste-id uint) 
  (disputed-oracle principal) 
  (dispute-type (string-ascii 30)) 
  (evidence (string-ascii 200)))
  (let
    (
      (new-dispute-id (+ (var-get dispute-counter) u1))
      (timestamp (+ (var-get dispute-counter) u1))
    )
    (asserts! (> waste-id u0) ERR_INVALID_WASTE_ID)
    (asserts! (> (len evidence) u0) ERR_NO_EVIDENCE)
    (var-set dispute-counter new-dispute-id)
    (map-set waste-disputes
      { dispute-id: new-dispute-id }
      {
        waste-id: waste-id,
        filed-by: tx-sender,
        disputed-oracle: disputed-oracle,
        dispute-type: dispute-type,
        evidence: evidence,
        filed-at: timestamp,
        status: "pending",
        resolved-at: none,
        resolution: none,
        resolved-by: none
      }
    )
    (unwrap-panic (update-oracle-score disputed-oracle u1 u0))
    (unwrap-panic (update-producer-history tx-sender u1 u0 u0))
    (ok new-dispute-id)
  )
)

(define-public (resolve-dispute 
  (dispute-id uint) 
  (resolution-type (string-ascii 20)) 
  (resolution-notes (string-ascii 200)))
  (let
    (
      (dispute-data (unwrap! (map-get? waste-disputes { dispute-id: dispute-id }) ERR_DISPUTE_NOT_FOUND))
      (timestamp (+ (var-get dispute-counter) u1))
      (is-arbiter (is-eq tx-sender (var-get arbiter-principal)))
    )
    (asserts! is-arbiter ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status dispute-data) "pending") ERR_ALREADY_RESOLVED)
    (asserts! (or (is-eq resolution-type "upheld") (is-eq resolution-type "dismissed")) ERR_INVALID_RESOLUTION)
    (map-set waste-disputes
      { dispute-id: dispute-id }
      (merge dispute-data {
        status: "resolved",
        resolved-at: (some timestamp),
        resolution: (some resolution-notes),
        resolved-by: (some tx-sender)
      })
    )
    (if (is-eq resolution-type "upheld")
      (begin
        (unwrap-panic (update-oracle-score (get disputed-oracle dispute-data) u0 u1))
        (unwrap-panic (update-producer-history (get filed-by dispute-data) u0 u1 u0))
      )
      (unwrap-panic (update-producer-history (get filed-by dispute-data) u0 u0 u1))
    )
    (ok true)
  )
)

(define-public (set-arbiter (new-arbiter principal))
  (begin
    (asserts! (is-eq tx-sender (var-get arbiter-principal)) ERR_UNAUTHORIZED)
    (var-set arbiter-principal new-arbiter)
    (ok true)
  )
)

(define-private (update-oracle-score (oracle principal) (disputes-inc uint) (against-inc uint))
  (let
    (
      (current-score (default-to 
        { total-disputes: u0, resolved-against: u0, accuracy-score: u100 }
        (map-get? oracle-dispute-score { oracle: oracle })))
      (new-total (+ (get total-disputes current-score) disputes-inc))
      (new-against (+ (get resolved-against current-score) against-inc))
      (new-accuracy (if (> new-total u0) 
        (- u100 (/ (* new-against u100) new-total)) 
        u100))
    )
    (map-set oracle-dispute-score
      { oracle: oracle }
      {
        total-disputes: new-total,
        resolved-against: new-against,
        accuracy-score: new-accuracy
      }
    )
    (ok true)
  )
)

(define-private (update-producer-history (producer principal) (filed-inc uint) (won-inc uint) (lost-inc uint))
  (let
    (
      (current-history (default-to 
        { filed-disputes: u0, won-disputes: u0, lost-disputes: u0 }
        (map-get? producer-dispute-history { producer: producer })))
    )
    (map-set producer-dispute-history
      { producer: producer }
      {
        filed-disputes: (+ (get filed-disputes current-history) filed-inc),
        won-disputes: (+ (get won-disputes current-history) won-inc),
        lost-disputes: (+ (get lost-disputes current-history) lost-inc)
      }
    )
    (ok true)
  )
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? waste-disputes { dispute-id: dispute-id })
)

(define-read-only (get-oracle-score (oracle principal))
  (map-get? oracle-dispute-score { oracle: oracle })
)

(define-read-only (get-producer-history (producer principal))
  (map-get? producer-dispute-history { producer: producer })
)

(define-read-only (get-current-dispute-id)
  (var-get dispute-counter)
)

(define-read-only (get-arbiter)
  (var-get arbiter-principal)
)