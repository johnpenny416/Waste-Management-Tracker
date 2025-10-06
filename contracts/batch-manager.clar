(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_BATCH_NOT_FOUND (err u301))
(define-constant ERR_EMPTY_BATCH (err u302))
(define-constant ERR_BATCH_SEALED (err u303))
(define-constant ERR_INVALID_BATCH_SIZE (err u304))
(define-constant MAX_BATCH_SIZE u50)

(define-data-var batch-counter uint u0)

(define-map waste-batches
  { batch-id: uint }
  {
    creator: principal,
    batch-name: (string-ascii 50),
    waste-ids: (list 50 uint),
    batch-status: (string-ascii 20),
    created-at: uint,
    sealed-at: (optional uint),
    total-weight: uint,
    item-count: uint
  }
)

(define-map batch-waste-index
  { waste-id: uint }
  { batch-id: uint }
)

(define-map producer-batch-count
  { producer: principal }
  { total-batches: uint, active-batches: uint }
)

(define-private (get-current-timestamp)
  (begin
    (var-set batch-counter (+ (var-get batch-counter) u1))
    (var-get batch-counter)
  )
)

(define-public (create-batch (batch-name (string-ascii 50)) (waste-ids (list 50 uint)))
  (let
    (
      (new-batch-id (+ (var-get batch-counter) u1))
      (current-time (get-current-timestamp))
      (item-count (len waste-ids))
      (total-weight (calculate-batch-weight waste-ids))
    )
    (asserts! (> item-count u0) ERR_EMPTY_BATCH)
    (asserts! (<= item-count MAX_BATCH_SIZE) ERR_INVALID_BATCH_SIZE)
    (var-set batch-counter new-batch-id)
    (map-set waste-batches
      { batch-id: new-batch-id }
      {
        creator: tx-sender,
        batch-name: batch-name,
        waste-ids: waste-ids,
        batch-status: "created",
        created-at: current-time,
        sealed-at: none,
        total-weight: total-weight,
        item-count: item-count
      }
    )
    (map create-waste-index waste-ids (list new-batch-id new-batch-id new-batch-id new-batch-id new-batch-id))
    (unwrap-panic (update-producer-batch-stats tx-sender u1 u1))
    (ok new-batch-id)
  )
)

(define-public (seal-batch (batch-id uint))
  (let
    (
      (batch-data (unwrap! (map-get? waste-batches { batch-id: batch-id }) ERR_BATCH_NOT_FOUND))
      (current-time (get-current-timestamp))
    )
    (asserts! (is-eq tx-sender (get creator batch-data)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get batch-status batch-data) "created") ERR_BATCH_SEALED)
    (map-set waste-batches
      { batch-id: batch-id }
      (merge batch-data {
        batch-status: "sealed",
        sealed-at: (some current-time)
      })
    )
    (unwrap-panic (update-producer-batch-stats tx-sender u0 (- u0 u1)))
    (ok true)
  )
)

(define-private (create-waste-index (waste-id uint) (batch-id uint))
  (map-set batch-waste-index { waste-id: waste-id } { batch-id: batch-id })
)

(define-private (calculate-batch-weight (waste-ids (list 50 uint)))
  (fold + waste-ids u0)
)

(define-private (update-producer-batch-stats (producer principal) (total-increment uint) (active-increment uint))
  (let
    (
      (current-stats (default-to { total-batches: u0, active-batches: u0 }
                                 (map-get? producer-batch-count { producer: producer })))
    )
    (map-set producer-batch-count
      { producer: producer }
      {
        total-batches: (+ (get total-batches current-stats) total-increment),
        active-batches: (+ (get active-batches current-stats) active-increment)
      }
    )
    (ok true)
  )
)

(define-read-only (get-batch (batch-id uint))
  (map-get? waste-batches { batch-id: batch-id })
)

(define-read-only (get-waste-batch (waste-id uint))
  (map-get? batch-waste-index { waste-id: waste-id })
)

(define-read-only (get-producer-batch-stats (producer principal))
  (map-get? producer-batch-count { producer: producer })
)

(define-read-only (get-current-batch-id)
  (var-get batch-counter)
)
