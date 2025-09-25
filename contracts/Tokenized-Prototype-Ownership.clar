

(define-non-fungible-token prototype-nft uint)

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-factory (err u101))
(define-constant err-not-token-owner (err u102))
(define-constant err-prototype-not-found (err u103))
(define-constant err-insufficient-funding (err u104))
(define-constant err-already-funded (err u105))
(define-constant err-not-funded (err u106))
(define-constant err-already-in-production (err u107))
(define-constant err-not-in-production (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-invalid-lifecycle-stage (err u110))
(define-constant err-garment-disposed (err u111))
(define-constant err-invalid-condition-score (err u112))
(define-constant err-invalid-recycling-score (err u113))

(define-data-var prototype-id-nonce uint u1)
(define-data-var factory-count uint u0)

(define-map factories principal
  {
    name: (string-ascii 50),
    verified: bool,
    total-prototypes: uint,
    registration-block: uint
  }
)

(define-map prototypes uint
  {
    factory: principal,
    name: (string-ascii 100),
    description: (string-ascii 500),
    funding-goal: uint,
    current-funding: uint,
    production-status: (string-ascii 20),
    creation-block: uint,
    funding-deadline: uint,
    metadata-uri: (optional (string-ascii 256))
  }
)

(define-map prototype-funders {prototype-id: uint, funder: principal} uint)
(define-map factory-prototypes {factory: principal, index: uint} uint)
(define-map prototype-investors uint (list 50 principal))

;; Garment Lifecycle Management Maps
(define-map prototype-lifecycle uint
  {
    lifecycle-stage: (string-ascii 20), ;; "active", "repair", "resale", "disposed"
    repair-count: uint,
    resale-count: uint,
    condition-score: uint, ;; 0-100
    recycling-score: uint, ;; 0-100
    disposal-method: (optional (string-ascii 100)),
    active: bool
  }
)

;; Provenance tracking for prototypes
(define-map provenance-events uint
  {
    prototype-id: uint,
    event-type: (string-ascii 50),
    description: (string-ascii 500),
    location: (string-ascii 100),
    timestamp: uint,
    verifier: principal,
    additional-data: (optional (string-ascii 200))
  }
)

(define-map prototype-provenance-count uint uint)

;; Lifecycle events tracking
(define-map lifecycle-events uint
  {
    prototype-id: uint,
    event-type: (string-ascii 20), ;; "repair", "resale", "disposal"
    description: (string-ascii 300),
    cost: uint,
    service-provider: (optional principal),
    condition-impact: int, ;; Can be negative for damage or positive for improvement
    timestamp: uint,
    verifier: principal,
    linked-provenance-event: uint
  }
)

(define-map prototype-lifecycle-event-count uint uint)

(define-public (register-factory (name (string-ascii 50)))
  (begin
    (asserts! (is-none (map-get? factories tx-sender)) (err u110))
    (map-set factories tx-sender
      {
        name: name,
        verified: false,
        total-prototypes: u0,
        registration-block: stacks-block-height
      }
    )
    (var-set factory-count (+ (var-get factory-count) u1))
    (ok true)
  )
)

(define-public (verify-factory (factory principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? factories factory)) (err u111))
    (map-set factories factory
      (merge (unwrap-panic (map-get? factories factory)) {verified: true})
    )
    (ok true)
  )
)

(define-public (mint-prototype
    (name (string-ascii 100))
    (description (string-ascii 500))
    (funding-goal uint)
    (funding-duration uint)
    (metadata-uri (optional (string-ascii 256))))
  (let (
    (current-id (var-get prototype-id-nonce))
    (factory-data (unwrap! (map-get? factories tx-sender) err-not-factory))
  )
    (asserts! (get verified factory-data) err-not-factory)
    (try! (nft-mint? prototype-nft current-id tx-sender))
    (map-set prototypes current-id
      {
        factory: tx-sender,
        name: name,
        description: description,
        funding-goal: funding-goal,
        current-funding: u0,
        production-status: "concept",
        creation-block: stacks-block-height,
        funding-deadline: (+ stacks-block-height funding-duration),
        metadata-uri: metadata-uri
      }
    )
    (map-set factory-prototypes
      {factory: tx-sender, index: (get total-prototypes factory-data)}
      current-id
    )
    (map-set factories tx-sender
      (merge factory-data {total-prototypes: (+ (get total-prototypes factory-data) u1)})
    )
    
    ;; Initialize lifecycle data for garment tracking
    (map-set prototype-lifecycle current-id
      {
        lifecycle-stage: "active",
        repair-count: u0,
        resale-count: u0,
        condition-score: u100, ;; Start with perfect condition
        recycling-score: u0,   ;; No recycling initially
        disposal-method: none,
        active: true
      }
    )
    
    ;; Initialize counters for events
    (map-set prototype-provenance-count current-id u0)
    (map-set prototype-lifecycle-event-count current-id u0)
    
    ;; Create initial provenance event
    (map-set provenance-events u0
      {
        prototype-id: current-id,
        event-type: "creation",
        description: "Prototype created and minted as NFT",
        location: "Factory",
        timestamp: stacks-block-height,
        verifier: tx-sender,
        additional-data: (some "Initial minting")
      }
    )
    (map-set prototype-provenance-count current-id u1)
    
    (var-set prototype-id-nonce (+ current-id u1))
    (ok current-id)
  )
)

(define-public (fund-prototype (prototype-id uint) (amount uint))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (current-funding (get current-funding prototype-data))
    (funding-goal (get funding-goal prototype-data))
    (existing-funding (default-to u0 (map-get? prototype-funders {prototype-id: prototype-id, funder: tx-sender})))
  )
    (asserts! (< stacks-block-height (get funding-deadline prototype-data)) (err u112))
    (asserts! (is-eq (get production-status prototype-data) "concept") (err u113))
    (asserts! (> amount u0) (err u114))
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set prototype-funders
      {prototype-id: prototype-id, funder: tx-sender}
      (+ existing-funding amount)
    )
    (let ((new-funding (+ current-funding amount)))
      (map-set prototypes prototype-id
        (merge prototype-data {current-funding: new-funding})
      )
      (if (and (is-eq existing-funding u0) (< (len (default-to (list) (map-get? prototype-investors prototype-id))) u50))
        (map-set prototype-investors prototype-id
          (unwrap-panic (as-max-len? (append (default-to (list) (map-get? prototype-investors prototype-id)) tx-sender) u50))
        )
        true
      )
      (if (>= new-funding funding-goal)
        (map-set prototypes prototype-id
          (merge (unwrap-panic (map-get? prototypes prototype-id)) {production-status: "funded"})
        )
        true
      )
      (ok new-funding)
    )
  )
)

(define-public (start-production (prototype-id uint))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (token-owner (unwrap! (nft-get-owner? prototype-nft prototype-id) err-prototype-not-found))
  )
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (asserts! (is-eq (get production-status prototype-data) "funded") err-not-funded)
    (map-set prototypes prototype-id
      (merge prototype-data {production-status: "production"})
    )
    (ok true)
  )
)

(define-public (complete-production (prototype-id uint))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (token-owner (unwrap! (nft-get-owner? prototype-nft prototype-id) err-prototype-not-found))
  )
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (asserts! (is-eq (get production-status prototype-data) "production") err-not-in-production)
    (map-set prototypes prototype-id
      (merge prototype-data {production-status: "completed"})
    )
    (ok true)
  )
)

(define-public (transfer-prototype (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender sender) err-not-token-owner)
    (try! (nft-transfer? prototype-nft token-id sender recipient))
    (ok true)
  )
)

(define-public (withdraw-funding (prototype-id uint))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (funding-amount (unwrap! (map-get? prototype-funders {prototype-id: prototype-id, funder: tx-sender}) (err u115)))
  )
    (asserts! (> stacks-block-height (get funding-deadline prototype-data)) (err u116))
    (asserts! (< (get current-funding prototype-data) (get funding-goal prototype-data)) (err u117))
    (try! (as-contract (stx-transfer? funding-amount tx-sender tx-sender)))
    (map-delete prototype-funders {prototype-id: prototype-id, funder: tx-sender})
    (map-set prototypes prototype-id
      (merge prototype-data {current-funding: (- (get current-funding prototype-data) funding-amount)})
    )
    (ok funding-amount)
  )
)

;; Record a repair event
(define-public (record-repair
    (prototype-id uint)
    (description (string-ascii 300))
    (cost uint)
    (service-provider (optional principal))
    (condition-impact int))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (lifecycle-data (unwrap! (map-get? prototype-lifecycle prototype-id) err-prototype-not-found))
    (current-event-count (default-to u0 (map-get? prototype-lifecycle-event-count prototype-id)))
    (current-provenance-count (default-to u0 (map-get? prototype-provenance-count prototype-id)))
    (new-condition-score (+ (get condition-score lifecycle-data) (if (> condition-impact 0) (to-uint condition-impact) u0)))
  )
    ;; Ensure prototype is not disposed
    (asserts! (get active lifecycle-data) err-garment-disposed)
    
    ;; Validate condition impact doesn't make score invalid
    (asserts! (<= new-condition-score u100) err-invalid-condition-score)
    
    ;; Create lifecycle event
    (map-set lifecycle-events current-event-count
      {
        prototype-id: prototype-id,
        event-type: "repair",
        description: description,
        cost: cost,
        service-provider: service-provider,
        condition-impact: condition-impact,
        timestamp: stacks-block-height,
        verifier: tx-sender,
        linked-provenance-event: current-provenance-count
      }
    )
    
    ;; Create linked provenance event
    (map-set provenance-events current-provenance-count
      {
        prototype-id: prototype-id,
        event-type: "repair",
        description: description,
        location: "Service Center",
        timestamp: stacks-block-height,
        verifier: tx-sender,
        additional-data: (some "Repair completed")
      }
    )
    
    ;; Update lifecycle data
    (map-set prototype-lifecycle prototype-id
      (merge lifecycle-data
        {
          repair-count: (+ (get repair-count lifecycle-data) u1),
          condition-score: new-condition-score
        }
      )
    )
    
    ;; Update counters
    (map-set prototype-lifecycle-event-count prototype-id (+ current-event-count u1))
    (map-set prototype-provenance-count prototype-id (+ current-provenance-count u1))
    
    (ok true)
  )
)

;; Record a resale event
(define-public (record-resale
    (prototype-id uint)
    (description (string-ascii 300))
    (platform (string-ascii 100))
    (sale-price uint)
    (condition-assessment uint))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (lifecycle-data (unwrap! (map-get? prototype-lifecycle prototype-id) err-prototype-not-found))
    (current-event-count (default-to u0 (map-get? prototype-lifecycle-event-count prototype-id)))
    (current-provenance-count (default-to u0 (map-get? prototype-provenance-count prototype-id)))
  )
    ;; Ensure prototype is not disposed
    (asserts! (get active lifecycle-data) err-garment-disposed)
    
    ;; Validate condition assessment
    (asserts! (<= condition-assessment u100) err-invalid-condition-score)
    
    ;; Create lifecycle event
    (map-set lifecycle-events current-event-count
      {
        prototype-id: prototype-id,
        event-type: "resale",
        description: description,
        cost: sale-price,
        service-provider: none,
        condition-impact: 0, ;; Resale doesn't change condition
        timestamp: stacks-block-height,
        verifier: tx-sender,
        linked-provenance-event: current-provenance-count
      }
    )
    
    ;; Create linked provenance event
    (map-set provenance-events current-provenance-count
      {
        prototype-id: prototype-id,
        event-type: "resale",
        description: description,
        location: platform,
        timestamp: stacks-block-height,
        verifier: tx-sender,
        additional-data: (some "Item resold")
      }
    )
    
    ;; Update lifecycle data
    (map-set prototype-lifecycle prototype-id
      (merge lifecycle-data
        {
          resale-count: (+ (get resale-count lifecycle-data) u1),
          condition-score: condition-assessment
        }
      )
    )
    
    ;; Update counters
    (map-set prototype-lifecycle-event-count prototype-id (+ current-event-count u1))
    (map-set prototype-provenance-count prototype-id (+ current-provenance-count u1))
    
    (ok true)
  )
)

;; Record disposal event (end of lifecycle)
(define-public (record-disposal
    (prototype-id uint)
    (disposal-method (string-ascii 100))
    (recycling-score uint)
    (disposal-cost uint))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (lifecycle-data (unwrap! (map-get? prototype-lifecycle prototype-id) err-prototype-not-found))
    (current-event-count (default-to u0 (map-get? prototype-lifecycle-event-count prototype-id)))
    (current-provenance-count (default-to u0 (map-get? prototype-provenance-count prototype-id)))
  )
    ;; Ensure prototype is not already disposed
    (asserts! (get active lifecycle-data) err-garment-disposed)
    
    ;; Validate recycling score
    (asserts! (<= recycling-score u100) err-invalid-recycling-score)
    
    ;; Create lifecycle event
    (map-set lifecycle-events current-event-count
      {
        prototype-id: prototype-id,
        event-type: "disposal",
        description: disposal-method,
        cost: disposal-cost,
        service-provider: none,
        condition-impact: -100, ;; Disposal ends the prototype
        timestamp: stacks-block-height,
        verifier: tx-sender,
        linked-provenance-event: current-provenance-count
      }
    )
    
    ;; Create linked provenance event
    (map-set provenance-events current-provenance-count
      {
        prototype-id: prototype-id,
        event-type: "disposal",
        description: disposal-method,
        location: "Disposal Facility",
        timestamp: stacks-block-height,
        verifier: tx-sender,
        additional-data: (some "End of lifecycle")
      }
    )
    
    ;; Update lifecycle data - mark as disposed
    (map-set prototype-lifecycle prototype-id
      (merge lifecycle-data
        {
          lifecycle-stage: "disposed",
          recycling-score: recycling-score,
          disposal-method: (some disposal-method),
          active: false
        }
      )
    )
    
    ;; Update counters
    (map-set prototype-lifecycle-event-count prototype-id (+ current-event-count u1))
    (map-set prototype-provenance-count prototype-id (+ current-provenance-count u1))
    
    (ok true)
  )
)

;; Add general provenance event
(define-public (add-provenance-event
    (prototype-id uint)
    (event-type (string-ascii 50))
    (description (string-ascii 500))
    (location (string-ascii 100))
    (additional-data (optional (string-ascii 200))))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (current-count (default-to u0 (map-get? prototype-provenance-count prototype-id)))
  )
    (map-set provenance-events current-count
      {
        prototype-id: prototype-id,
        event-type: event-type,
        description: description,
        location: location,
        timestamp: stacks-block-height,
        verifier: tx-sender,
        additional-data: additional-data
      }
    )
    
    (map-set prototype-provenance-count prototype-id (+ current-count u1))
    (ok true)
  )
)

(define-read-only (get-last-token-id)
  (ok (- (var-get prototype-id-nonce) u1))
)

(define-read-only (get-token-uri (token-id uint))
  (ok (get metadata-uri (unwrap! (map-get? prototypes token-id) err-prototype-not-found)))
)

(define-read-only (get-owner (token-id uint))
  (ok (nft-get-owner? prototype-nft token-id))
)

(define-read-only (get-prototype-data (prototype-id uint))
  (ok (map-get? prototypes prototype-id))
)

(define-read-only (get-factory-data (factory principal))
  (ok (map-get? factories factory))
)

(define-read-only (get-funding-amount (prototype-id uint) (funder principal))
  (ok (map-get? prototype-funders {prototype-id: prototype-id, funder: funder}))
)

(define-read-only (get-prototype-investors (prototype-id uint))
  (ok (map-get? prototype-investors prototype-id))
)

(define-read-only (get-factory-prototype (factory principal) (index uint))
  (ok (map-get? factory-prototypes {factory: factory, index: index}))
)

(define-read-only (get-factory-count)
  (ok (var-get factory-count))
)

(define-read-only (check-funding-deadline (prototype-id uint))
  (match (map-get? prototypes prototype-id)
    prototype-data (ok (> stacks-block-height (get funding-deadline prototype-data)))
    (err err-prototype-not-found)
  )
)

(define-read-only (calculate-funding-progress (prototype-id uint))
  (match (map-get? prototypes prototype-id)
    prototype-data 
    (ok {
      current: (get current-funding prototype-data),
      goal: (get funding-goal prototype-data),
      percentage: (if (is-eq (get funding-goal prototype-data) u0) u0 
                    (/ (* (get current-funding prototype-data) u100) (get funding-goal prototype-data)))
    })
    (err err-prototype-not-found)
  )
)

;; New lifecycle and sustainability read-only functions

(define-read-only (get-prototype-lifecycle (prototype-id uint))
  (ok (map-get? prototype-lifecycle prototype-id))
)

(define-read-only (get-provenance-event (event-id uint))
  (ok (map-get? provenance-events event-id))
)

(define-read-only (get-lifecycle-event (event-id uint))
  (ok (map-get? lifecycle-events event-id))
)

(define-read-only (get-prototype-provenance-count (prototype-id uint))
  (ok (default-to u0 (map-get? prototype-provenance-count prototype-id)))
)

(define-read-only (get-prototype-lifecycle-event-count (prototype-id uint))
  (ok (default-to u0 (map-get? prototype-lifecycle-event-count prototype-id)))
)

;; Calculate sustainability score for circular economy metrics
(define-read-only (calculate-sustainability-score (prototype-id uint))
  (match (map-get? prototype-lifecycle prototype-id)
    lifecycle-data 
    (ok {
      condition-score: (get condition-score lifecycle-data),
      recycling-score: (get recycling-score lifecycle-data),
      repair-count: (get repair-count lifecycle-data),
      resale-count: (get resale-count lifecycle-data),
      sustainability-index: (+ 
        (/ (get condition-score lifecycle-data) u4)
        (/ (get recycling-score lifecycle-data) u4)
        (* (get repair-count lifecycle-data) u5)
        (* (get resale-count lifecycle-data) u10))
    })
    err-prototype-not-found
  )
)

;; Get comprehensive prototype report including lifecycle data
(define-read-only (get-prototype-report (prototype-id uint))
  (let (
    (prototype-data (unwrap! (map-get? prototypes prototype-id) err-prototype-not-found))
    (lifecycle-data (unwrap! (map-get? prototype-lifecycle prototype-id) err-prototype-not-found))
    (provenance-count (default-to u0 (map-get? prototype-provenance-count prototype-id)))
    (lifecycle-event-count (default-to u0 (map-get? prototype-lifecycle-event-count prototype-id)))
  )
    (ok {
      prototype: prototype-data,
      lifecycle: lifecycle-data,
      total-provenance-events: provenance-count,
      total-lifecycle-events: lifecycle-event-count
    })
  )
)
