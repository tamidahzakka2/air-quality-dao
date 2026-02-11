;; Air Quality Monitoring DAO
;; A decentralized system for rewarding verified IoT air quality sensor operators

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-sensor-exists (err u101))
(define-constant err-sensor-not-found (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-data (err u104))
(define-constant err-sensor-inactive (err u105))
(define-constant err-too-soon (err u106))
(define-constant err-insufficient-balance (err u107))
(define-constant err-proposal-not-found (err u108))
(define-constant err-already-voted (err u109))
(define-constant err-proposal-expired (err u110))
(define-constant err-invalid-coordinates (err u111))
(define-constant err-invalid-metrics (err u112))

;; Data Variables
(define-data-var base-reward uint u1000)
(define-data-var quality-bonus uint u500)
(define-data-var min-submission-interval uint u3600)
(define-data-var treasury-balance uint u0)
(define-data-var total-sensors uint u0)
(define-data-var total-readings uint u0)
(define-data-var proposal-count uint u0)
(define-data-var governance-threshold uint u100000)

;; Data Maps
(define-map sensors
  { sensor-id: (string-ascii 64) }
  {
    operator: principal,
    latitude: int,
    longitude: int,
    registered-at: uint,
    active: bool,
    reputation-score: uint,
    total-submissions: uint,
    last-submission: uint
  }
)

(define-map readings
  { sensor-id: (string-ascii 64), reading-id: uint }
  {
    pm25: uint,
    pm10: uint,
    co2: uint,
    temperature: uint,
    humidity: uint,
    quality-score: uint,
    timestamp: uint,
    reward-amount: uint
  }
)

(define-map sensor-rewards
  { operator: principal }
  {
    total-earned: uint,
    pending-rewards: uint,
    last-claim: uint,
    readings-count: uint
  }
)

(define-map reading-counter
  { sensor-id: (string-ascii 64) }
  { count: uint }
)

(define-map proposals
  { proposal-id: uint }
  {
    proposer: principal,
    description: (string-ascii 256),
    parameter-name: (string-ascii 32),
    parameter-value: uint,
    votes-for: uint,
    votes-against: uint,
    created-at: uint,
    expires-at: uint,
    executed: bool
  }
)

(define-map votes
  { proposal-id: uint, voter: principal }
  { vote-amount: uint, support: bool }
)

;; Private Functions

(define-private (calculate-quality-score (pm25 uint) (pm10 uint) (co2 uint) (temp uint) (humidity uint))
  (let
    (
      (pm25-score (if (<= pm25 u25) u20 (if (<= pm25 u50) u15 (if (<= pm25 u100) u10 u5))))
      (pm10-score (if (<= pm10 u50) u20 (if (<= pm10 u100) u15 (if (<= pm10 u150) u10 u5))))
      (co2-score (if (<= co2 u1000) u20 (if (<= co2 u2000) u15 (if (<= co2 u5000) u10 u5))))
      (temp-score (if (and (>= temp u15) (<= temp u30)) u20 (if (and (>= temp u10) (<= temp u35)) u15 u10)))
      (humidity-score (if (and (>= humidity u30) (<= humidity u70)) u20 (if (and (>= humidity u20) (<= humidity u80)) u15 u10)))
    )
    (+ pm25-score (+ pm10-score (+ co2-score (+ temp-score humidity-score))))
  )
)

(define-private (calculate-reward (quality-score uint) (reputation uint))
  (let
    (
      (base (var-get base-reward))
      (bonus (if (>= quality-score u80) (var-get quality-bonus) u0))
      (reputation-multiplier (/ reputation u100))
    )
    (+ base (+ bonus (* base (/ reputation-multiplier u100))))
  )
)

(define-private (validate-coordinates (latitude int) (longitude int))
  (and
    (and (>= latitude (- 9000)) (<= latitude 9000))
    (and (>= longitude (- 18000)) (<= longitude 18000))
  )
)

(define-private (validate-metrics (pm25 uint) (pm10 uint) (co2 uint) (temp uint) (humidity uint))
  (and
    (and (<= pm25 u1000) (<= pm10 u1000))
    (and (<= co2 u50000) (<= temp u100))
    (<= humidity u100)
  )
)

;; Public Functions - Sensor Management

(define-public (register-sensor (sensor-id (string-ascii 64)) (location { latitude: int, longitude: int }))
  (let
    (
      (latitude (get latitude location))
      (longitude (get longitude location))
    )
    (asserts! (validate-coordinates latitude longitude) err-invalid-coordinates)
    (asserts! (is-none (map-get? sensors { sensor-id: sensor-id })) err-sensor-exists)
    (map-set sensors
      { sensor-id: sensor-id }
      {
        operator: tx-sender,
        latitude: latitude,
        longitude: longitude,
        registered-at: stacks-block-height,
        active: true,
        reputation-score: u100,
        total-submissions: u0,
        last-submission: u0
      }
    )
    (map-set reading-counter { sensor-id: sensor-id } { count: u0 })
    (var-set total-sensors (+ (var-get total-sensors) u1))
    (ok true)
  )
)

(define-public (deactivate-sensor (sensor-id (string-ascii 64)))
  (let
    (
      (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-sensor-not-found))
    )
    (asserts! (is-eq tx-sender (get operator sensor)) err-unauthorized)
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor { active: false })
    )
    (ok true)
  )
)

(define-public (reactivate-sensor (sensor-id (string-ascii 64)))
  (let
    (
      (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-sensor-not-found))
    )
    (asserts! (is-eq tx-sender (get operator sensor)) err-unauthorized)
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor { active: true })
    )
    (ok true)
  )
)

;; Public Functions - Data Submission

(define-public (submit-reading 
  (sensor-id (string-ascii 64))
  (metrics { pm25: uint, pm10: uint, co2: uint, temp: uint, humidity: uint })
)
  (let
    (
      (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-sensor-not-found))
      (pm25 (get pm25 metrics))
      (pm10 (get pm10 metrics))
      (co2 (get co2 metrics))
      (temp (get temp metrics))
      (humidity (get humidity metrics))
      (time-since-last (- stacks-block-height (get last-submission sensor)))
      (quality-score (calculate-quality-score pm25 pm10 co2 temp humidity))
      (reward (calculate-reward quality-score (get reputation-score sensor)))
      (counter-data (unwrap! (map-get? reading-counter { sensor-id: sensor-id }) err-sensor-not-found))
      (reading-id (get count counter-data))
      (current-rewards (default-to 
        { total-earned: u0, pending-rewards: u0, last-claim: u0, readings-count: u0 }
        (map-get? sensor-rewards { operator: tx-sender })
      ))
    )
    (asserts! (is-eq tx-sender (get operator sensor)) err-unauthorized)
    (asserts! (get active sensor) err-sensor-inactive)
    (asserts! (validate-metrics pm25 pm10 co2 temp humidity) err-invalid-metrics)
    (asserts! (>= time-since-last (var-get min-submission-interval)) err-too-soon)
    
    (map-set readings
      { sensor-id: sensor-id, reading-id: reading-id }
      {
        pm25: pm25,
        pm10: pm10,
        co2: co2,
        temperature: temp,
        humidity: humidity,
        quality-score: quality-score,
        timestamp: stacks-block-height,
        reward-amount: reward
      }
    )
    
    (map-set reading-counter
      { sensor-id: sensor-id }
      { count: (+ reading-id u1) }
    )
    
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor 
        {
          last-submission: stacks-block-height,
          total-submissions: (+ (get total-submissions sensor) u1),
          reputation-score: (let ((new-rep (+ (get reputation-score sensor) (/ quality-score u20)))) (if (<= new-rep u200) new-rep u200))
        }
      )
    )
    
    (map-set sensor-rewards
      { operator: tx-sender }
      {
        total-earned: (get total-earned current-rewards),
        pending-rewards: (+ (get pending-rewards current-rewards) reward),
        last-claim: (get last-claim current-rewards),
        readings-count: (+ (get readings-count current-rewards) u1)
      }
    )
    
    (var-set total-readings (+ (var-get total-readings) u1))
    (ok reading-id)
  )
)

;; Public Functions - Rewards

(define-public (claim-rewards (sensor-id (string-ascii 64)))
  (let
    (
      (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-sensor-not-found))
      (reward-data (unwrap! (map-get? sensor-rewards { operator: tx-sender }) err-sensor-not-found))
      (pending (get pending-rewards reward-data))
    )
    (asserts! (is-eq tx-sender (get operator sensor)) err-unauthorized)
    (asserts! (> pending u0) err-insufficient-balance)
    (asserts! (>= (var-get treasury-balance) pending) err-insufficient-balance)
    
    (var-set treasury-balance (- (var-get treasury-balance) pending))
    
    (map-set sensor-rewards
      { operator: tx-sender }
      {
        total-earned: (+ (get total-earned reward-data) pending),
        pending-rewards: u0,
        last-claim: stacks-block-height,
        readings-count: (get readings-count reward-data)
      }
    )
    
    (ok pending)
  )
)

(define-public (fund-treasury (amount uint))
  (begin
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; Public Functions - Governance

(define-public (create-proposal 
  (description (string-ascii 256))
  (parameter-name (string-ascii 32))
  (parameter-value uint)
)
  (let
    (
      (proposal-id (var-get proposal-count))
    )
    (map-set proposals
      { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        description: description,
        parameter-name: parameter-name,
        parameter-value: parameter-value,
        votes-for: u0,
        votes-against: u0,
        created-at: stacks-block-height,
        expires-at: (+ stacks-block-height u1440),
        executed: false
      }
    )
    (var-set proposal-count (+ proposal-id u1))
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (support bool) (vote-weight uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-proposal-not-found))
      (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
    )
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (<= stacks-block-height (get expires-at proposal)) err-proposal-expired)
    
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      { vote-amount: vote-weight, support: support }
    )
    
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal
        {
          votes-for: (if support (+ (get votes-for proposal) vote-weight) (get votes-for proposal)),
          votes-against: (if support (get votes-against proposal) (+ (get votes-against proposal) vote-weight))
        }
      )
    )
    
    (ok true)
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) err-proposal-not-found))
      (param-name (get parameter-name proposal))
      (param-value (get parameter-value proposal))
    )
    (asserts! (not (get executed proposal)) err-invalid-data)
    (asserts! (>= (get votes-for proposal) (var-get governance-threshold)) err-insufficient-balance)
    
    (if (is-eq param-name "base-reward")
      (var-set base-reward param-value)
      (if (is-eq param-name "quality-bonus")
        (var-set quality-bonus param-value)
        (if (is-eq param-name "min-interval")
          (var-set min-submission-interval param-value)
          (if (is-eq param-name "gov-threshold")
            (var-set governance-threshold param-value)
            false
          )
        )
      )
    )
    
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { executed: true })
    )
    
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-sensor-info (sensor-id (string-ascii 64)))
  (map-get? sensors { sensor-id: sensor-id })
)

(define-read-only (get-reading (sensor-id (string-ascii 64)) (reading-id uint))
  (map-get? readings { sensor-id: sensor-id, reading-id: reading-id })
)

(define-read-only (get-operator-rewards (operator principal))
  (map-get? sensor-rewards { operator: operator })
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-treasury-balance)
  (ok (var-get treasury-balance))
)

(define-read-only (get-total-sensors)
  (ok (var-get total-sensors))
)

(define-read-only (get-total-readings)
  (ok (var-get total-readings))
)

(define-read-only (get-base-reward)
  (ok (var-get base-reward))
)

(define-read-only (get-reading-count (sensor-id (string-ascii 64)))
  (map-get? reading-counter { sensor-id: sensor-id })
)

(define-read-only (get-system-parameters)
  (ok {
    base-reward: (var-get base-reward),
    quality-bonus: (var-get quality-bonus),
    min-submission-interval: (var-get min-submission-interval),
    governance-threshold: (var-get governance-threshold),
    total-sensors: (var-get total-sensors),
    total-readings: (var-get total-readings),
    treasury-balance: (var-get treasury-balance)
  })
)

;; title: air-quality-dao
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

