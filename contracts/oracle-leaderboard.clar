(define-constant ERR_UNAUTHORIZED (err u500))
(define-constant ERR_ORACLE_NOT_FOUND (err u501))
(define-constant ERR_INVALID_RANK (err u502))
(define-constant ERR_ALREADY_REGISTERED (err u503))
(define-constant PERFORMANCE_MULTIPLIER u1000)
(define-constant RANK_THRESHOLD u10)

(define-data-var leaderboard-owner principal tx-sender)
(define-data-var total-oracles uint u0)
(define-data-var season-counter uint u1)

(define-map oracle-performance
  { oracle: principal }
  {
    total-updates: uint,
    successful-updates: uint,
    failed-updates: uint,
    average-response-time: uint,
    performance-score: uint,
    rank: uint,
    last-update: uint,
    active: bool
  }
)

(define-map season-leaderboard
  { season: uint, rank: uint }
  {
    oracle: principal,
    score: uint,
    updates: uint
  }
)

(define-map oracle-achievements
  { oracle: principal, achievement-type: (string-ascii 30) }
  { unlocked-at: uint, bonus-points: uint }
)

(define-public (register-oracle-performance (oracle principal))
  (let
    (
      (existing (map-get? oracle-performance { oracle: oracle }))
    )
    (asserts! (is-none existing) ERR_ALREADY_REGISTERED)
    (map-set oracle-performance
      { oracle: oracle }
      {
        total-updates: u0,
        successful-updates: u0,
        failed-updates: u0,
        average-response-time: u0,
        performance-score: u0,
        rank: u0,
        last-update: u0,
        active: true
      }
    )
    (var-set total-oracles (+ (var-get total-oracles) u1))
    (ok true)
  )
)

(define-public (record-update (oracle principal) (success bool) (response-time uint))
  (let
    (
      (perf-data (unwrap! (map-get? oracle-performance { oracle: oracle }) ERR_ORACLE_NOT_FOUND))
      (new-total (+ (get total-updates perf-data) u1))
      (new-successful (if success (+ (get successful-updates perf-data) u1) (get successful-updates perf-data)))
      (new-failed (if success (get failed-updates perf-data) (+ (get failed-updates perf-data) u1)))
      (new-avg-time (/ (+ (* (get average-response-time perf-data) (get total-updates perf-data)) response-time) new-total))
      (new-score (calculate-performance-score new-successful new-failed new-avg-time))
    )
    (map-set oracle-performance
      { oracle: oracle }
      (merge perf-data {
        total-updates: new-total,
        successful-updates: new-successful,
        failed-updates: new-failed,
        average-response-time: new-avg-time,
        performance-score: new-score,
        last-update: stacks-block-height
      })
    )
    (unwrap-panic (check-achievements oracle new-total new-successful))
    (ok new-score)
  )
)

(define-public (finalize-season-rankings)
  (begin
    (asserts! (is-eq tx-sender (var-get leaderboard-owner)) ERR_UNAUTHORIZED)
    (var-set season-counter (+ (var-get season-counter) u1))
    (ok (var-get season-counter))
  )
)

(define-private (calculate-performance-score (successful uint) (failed uint) (avg-time uint))
  (let
    (
      (success-rate (if (> (+ successful failed) u0) 
        (/ (* successful PERFORMANCE_MULTIPLIER) (+ successful failed))
        u0))
      (time-penalty (if (> avg-time u100) (/ avg-time u10) u0))
      (raw-score (if (> success-rate time-penalty) (- success-rate time-penalty) u0))
    )
    raw-score
  )
)

(define-private (check-achievements (oracle principal) (total-updates uint) (successful-updates uint))
  (begin
    (and
      (if (is-eq total-updates u100)
        (map-set oracle-achievements 
          { oracle: oracle, achievement-type: "century-club" }
          { unlocked-at: stacks-block-height, bonus-points: u500 })
        true)
      (if (is-eq successful-updates u50)
        (map-set oracle-achievements 
          { oracle: oracle, achievement-type: "reliable-updater" }
          { unlocked-at: stacks-block-height, bonus-points: u300 })
        true)
    )
    (ok true)
  )
)

(define-read-only (get-oracle-performance (oracle principal))
  (map-get? oracle-performance { oracle: oracle })
)

(define-read-only (get-season-ranking (season uint) (rank uint))
  (map-get? season-leaderboard { season: season, rank: rank })
)

(define-read-only (get-achievement (oracle principal) (achievement-type (string-ascii 30)))
  (map-get? oracle-achievements { oracle: oracle, achievement-type: achievement-type })
)

(define-read-only (get-current-season)
  (var-get season-counter)
)

(define-read-only (get-total-oracles)
  (var-get total-oracles)
)
