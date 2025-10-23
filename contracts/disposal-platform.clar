;; Disposal Platform for Solar Panel Recycling
;; Manages collection coordination, dismantling processes, material recovery, and environmental compliance

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))

(define-data-var batch-nonce uint u0)

(define-map recycling-batches
  { batch-id: uint }
  {
    collector: principal,
    panel-count: uint,
    collection-location: (string-ascii 50),
    status: (string-ascii 20),
    collected-at: uint,
    dismantled: bool,
    materials-recovered: bool,
    compliance-certified: bool
  }
)

(define-map dismantling-records
  { batch-id: uint }
  {
    processor: principal,
    process-hash: (string-ascii 64),
    hazardous-materials: bool,
    dismantled-at: uint
  }
)

(define-map material-recovery
  { batch-id: uint, material-type: (string-ascii 30) }
  {
    quantity: uint,
    recovery-rate: uint,
    recovered-by: principal,
    recovered-at: uint
  }
)

(define-map compliance-records
  { batch-id: uint }
  {
    regulation-type: (string-ascii 50),
    certification-hash: (string-ascii 64),
    certified-by: principal,
    expiry-date: uint,
    compliant: bool
  }
)

(define-map recyclers
  { recycler: principal }
  { verified: bool, batches-processed: uint, recovery-rating: uint }
)

(define-public (register-recycler)
  (ok (map-set recyclers
    { recycler: tx-sender }
    { verified: false, batches-processed: u0, recovery-rating: u0 }
  ))
)

(define-public (verify-recycler (recycler principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (let
      (
        (recycler-data (unwrap! (map-get? recyclers { recycler: recycler }) err-not-found))
      )
      (ok (map-set recyclers
        { recycler: recycler }
        (merge recycler-data { verified: true })
      ))
    )
  )
)

(define-public (create-collection-batch
  (panel-count uint)
  (collection-location (string-ascii 50)))
  (let
    (
      (batch-id (var-get batch-nonce))
      (recycler-data (unwrap! (map-get? recyclers { recycler: tx-sender }) err-not-found))
    )
    (asserts! (get verified recycler-data) err-unauthorized)
    (asserts! (> panel-count u0) err-invalid-status)
    (map-set recycling-batches
      { batch-id: batch-id }
      {
        collector: tx-sender,
        panel-count: panel-count,
        collection-location: collection-location,
        status: "collected",
        collected-at: stacks-block-height,
        dismantled: false,
        materials-recovered: false,
        compliance-certified: false
      }
    )
    (var-set batch-nonce (+ batch-id u1))
    (ok batch-id)
  )
)

(define-public (record-dismantling
  (batch-id uint)
  (process-hash (string-ascii 64))
  (hazardous-materials bool))
  (let
    (
      (batch (unwrap! (map-get? recycling-batches { batch-id: batch-id }) err-not-found))
      (recycler-data (unwrap! (map-get? recyclers { recycler: tx-sender }) err-not-found))
    )
    (asserts! (get verified recycler-data) err-unauthorized)
    (asserts! (is-eq (get status batch) "collected") err-invalid-status)
    (map-set dismantling-records
      { batch-id: batch-id }
      {
        processor: tx-sender,
        process-hash: process-hash,
        hazardous-materials: hazardous-materials,
        dismantled-at: stacks-block-height
      }
    )
    (ok (map-set recycling-batches
      { batch-id: batch-id }
      (merge batch { dismantled: true, status: "dismantled" })
    ))
  )
)

(define-public (record-material-recovery
  (batch-id uint)
  (material-type (string-ascii 30))
  (quantity uint)
  (recovery-rate uint))
  (let
    (
      (batch (unwrap! (map-get? recycling-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (get dismantled batch) err-invalid-status)
    (asserts! (<= recovery-rate u100) err-invalid-status)
    (ok (map-set material-recovery
      { batch-id: batch-id, material-type: material-type }
      {
        quantity: quantity,
        recovery-rate: recovery-rate,
        recovered-by: tx-sender,
        recovered-at: stacks-block-height
      }
    ))
  )
)

(define-public (mark-materials-recovered (batch-id uint))
  (let
    (
      (batch (unwrap! (map-get? recycling-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get collector batch)) err-unauthorized)
    (asserts! (get dismantled batch) err-invalid-status)
    (ok (map-set recycling-batches
      { batch-id: batch-id }
      (merge batch { materials-recovered: true, status: "recovered" })
    ))
  )
)

(define-public (certify-compliance
  (batch-id uint)
  (regulation-type (string-ascii 50))
  (certification-hash (string-ascii 64))
  (expiry-date uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (let
      (
        (batch (unwrap! (map-get? recycling-batches { batch-id: batch-id }) err-not-found))
      )
      (asserts! (get materials-recovered batch) err-invalid-status)
      (map-set compliance-records
        { batch-id: batch-id }
        {
          regulation-type: regulation-type,
          certification-hash: certification-hash,
          certified-by: tx-sender,
          expiry-date: expiry-date,
          compliant: true
        }
      )
      (ok (map-set recycling-batches
        { batch-id: batch-id }
        (merge batch { compliance-certified: true, status: "certified" })
      ))
    )
  )
)

(define-read-only (get-batch (batch-id uint))
  (ok (map-get? recycling-batches { batch-id: batch-id }))
)

(define-read-only (get-dismantling-record (batch-id uint))
  (ok (map-get? dismantling-records { batch-id: batch-id }))
)

(define-read-only (get-material-recovery (batch-id uint) (material-type (string-ascii 30)))
  (ok (map-get? material-recovery { batch-id: batch-id, material-type: material-type }))
)

(define-read-only (get-compliance-record (batch-id uint))
  (ok (map-get? compliance-records { batch-id: batch-id }))
)

(define-read-only (get-recycler-info (recycler principal))
  (ok (map-get? recyclers { recycler: recycler }))
)
