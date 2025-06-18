(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_STATUS (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_ORACLE (err u104))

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
