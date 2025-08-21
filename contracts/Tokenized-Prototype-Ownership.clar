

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
