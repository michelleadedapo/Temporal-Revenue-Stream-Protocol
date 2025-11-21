;; Temporal Revenue Stream Protocol
;; A robust contract for managing recurring payment streams with automated disbursements

;; Constants
(define-constant protocol-administrator tx-sender)
(define-constant err-admin-restricted (err u100))
(define-constant err-stream-absent (err u101))
(define-constant err-access-denied (err u102))
(define-constant err-duplicate-entry (err u103))
(define-constant err-value-invalid (err u104))
(define-constant err-duration-invalid (err u105))
(define-constant err-stream-dormant (err u106))
(define-constant err-transfer-failure (err u107))
(define-constant err-premature-claim (err u108))
(define-constant err-termination-duplicate (err u109))

;; Data Variables
(define-data-var stream-sequence uint u0)
(define-data-var protocol-commission-rate uint u250) ;; 2.5% (basis points)

;; Data Maps
(define-map revenue-streams
    uint
    {
        payer: principal,
        beneficiary: principal,
        disbursement-value: uint,
        cycle-duration: uint,
        genesis-block: uint,
        previous-disbursement-block: uint,
        upcoming-disbursement-block: uint,
        stream-enabled: bool,
        cumulative-disbursements: uint,
        stream-descriptor: (string-ascii 256)
    }
)

(define-map payer-streams
    principal
    (list 50 uint)
)

(define-map beneficiary-streams
    principal
    (list 50 uint)
)

(define-map stream-disbursements
    {stream-id: uint, disbursement-number: uint}
    {
        disbursement-value: uint,
        execution-height: uint,
        execution-timestamp: uint
    }
)

;; Private Functions
(define-private (compute-protocol-commission (value uint))
    (/ (* value (var-get protocol-commission-rate)) u10000)
)

(define-private (append-to-collection (element uint) (current-collection (list 50 uint)))
    (unwrap! (as-max-len? (append current-collection element) u50) current-collection)
)

;; Read-Only Functions
(define-read-only (retrieve-stream (stream-id uint))
    (ok (map-get? revenue-streams stream-id))
)

(define-read-only (retrieve-payer-streams (payer principal))
    (ok (default-to (list) (map-get? payer-streams payer)))
)

(define-read-only (retrieve-beneficiary-streams (beneficiary principal))
    (ok (default-to (list) (map-get? beneficiary-streams beneficiary)))
)

(define-read-only (retrieve-disbursement-record (stream-id uint) (disbursement-number uint))
    (ok (map-get? stream-disbursements {stream-id: stream-id, disbursement-number: disbursement-number}))
)

(define-read-only (check-disbursement-eligibility (stream-id uint))
    (match (map-get? revenue-streams stream-id)
        stream-data
        (ok (and 
            (get stream-enabled stream-data)
            (>= stacks-block-height (get upcoming-disbursement-block stream-data))
        ))
        (err err-stream-absent)
    )
)

(define-read-only (retrieve-upcoming-disbursement-value (stream-id uint))
    (match (map-get? revenue-streams stream-id)
        stream-data
        (ok (get disbursement-value stream-data))
        (err err-stream-absent)
    )
)

(define-read-only (retrieve-protocol-commission)
    (ok (var-get protocol-commission-rate))
)

;; Public Functions
(define-public (establish-stream 
    (beneficiary principal)
    (disbursement-value uint)
    (cycle-duration uint)
    (stream-descriptor (string-ascii 256))
)
    (let
        (
            (stream-id (+ (var-get stream-sequence) u1))
            (current-height stacks-block-height)
        )
        (asserts! (> disbursement-value u0) err-value-invalid)
        (asserts! (> cycle-duration u0) err-duration-invalid)
        (asserts! (not (is-eq tx-sender beneficiary)) err-access-denied)
        
        ;; Store revenue stream
        (map-set revenue-streams stream-id {
            payer: tx-sender,
            beneficiary: beneficiary,
            disbursement-value: disbursement-value,
            cycle-duration: cycle-duration,
            genesis-block: current-height,
            previous-disbursement-block: u0,
            upcoming-disbursement-block: (+ current-height cycle-duration),
            stream-enabled: true,
            cumulative-disbursements: u0,
            stream-descriptor: stream-descriptor
        })
        
        ;; Update payer streams collection
        (map-set payer-streams tx-sender
            (append-to-collection stream-id 
                (default-to (list) (map-get? payer-streams tx-sender))
            )
        )
        
        ;; Update beneficiary streams collection
        (map-set beneficiary-streams beneficiary
            (append-to-collection stream-id 
                (default-to (list) (map-get? beneficiary-streams beneficiary))
            )
        )
        
        ;; Increment sequence
        (var-set stream-sequence stream-id)
        
        (ok stream-id)
    )
)

(define-public (execute-disbursement (stream-id uint))
    (let
        (
            (stream-data (unwrap! (map-get? revenue-streams stream-id) err-stream-absent))
            (payer (get payer stream-data))
            (beneficiary (get beneficiary stream-data))
            (disbursement-value (get disbursement-value stream-data))
            (commission (compute-protocol-commission disbursement-value))
            (beneficiary-portion (- disbursement-value commission))
            (disbursement-number (+ (get cumulative-disbursements stream-data) u1))
        )
        (asserts! (get stream-enabled stream-data) err-stream-dormant)
        (asserts! (>= stacks-block-height (get upcoming-disbursement-block stream-data)) err-premature-claim)
        
        ;; Transfer disbursement from payer to beneficiary
        (try! (stx-transfer? beneficiary-portion payer beneficiary))
        
        ;; Transfer protocol commission to administrator
        (try! (stx-transfer? commission payer protocol-administrator))
        
        ;; Record disbursement
        (map-set stream-disbursements 
            {stream-id: stream-id, disbursement-number: disbursement-number}
            {
                disbursement-value: disbursement-value,
                execution-height: stacks-block-height,
                execution-timestamp: stacks-block-height
            }
        )
        
        ;; Update stream data
        (map-set revenue-streams stream-id
            (merge stream-data {
                previous-disbursement-block: stacks-block-height,
                upcoming-disbursement-block: (+ stacks-block-height (get cycle-duration stream-data)),
                cumulative-disbursements: disbursement-number
            })
        )
        
        (ok {disbursement-number: disbursement-number, disbursement-value: disbursement-value, commission: commission})
    )
)

(define-public (terminate-stream (stream-id uint))
    (let
        (
            (stream-data (unwrap! (map-get? revenue-streams stream-id) err-stream-absent))
        )
        (asserts! (or 
            (is-eq tx-sender (get payer stream-data))
            (is-eq tx-sender (get beneficiary stream-data))
        ) err-access-denied)
        (asserts! (get stream-enabled stream-data) err-termination-duplicate)
        
        (map-set revenue-streams stream-id
            (merge stream-data {stream-enabled: false})
        )
        
        (ok true)
    )
)

(define-public (reinstate-stream (stream-id uint))
    (let
        (
            (stream-data (unwrap! (map-get? revenue-streams stream-id) err-stream-absent))
        )
        (asserts! (is-eq tx-sender (get payer stream-data)) err-access-denied)
        (asserts! (not (get stream-enabled stream-data)) err-duplicate-entry)
        
        (map-set revenue-streams stream-id
            (merge stream-data {
                stream-enabled: true,
                upcoming-disbursement-block: (+ stacks-block-height (get cycle-duration stream-data))
            })
        )
        
        (ok true)
    )
)

(define-public (modify-disbursement-value (stream-id uint) (updated-value uint))
    (let
        (
            (stream-data (unwrap! (map-get? revenue-streams stream-id) err-stream-absent))
        )
        (asserts! (is-eq tx-sender (get beneficiary stream-data)) err-access-denied)
        (asserts! (> updated-value u0) err-value-invalid)
        
        (map-set revenue-streams stream-id
            (merge stream-data {disbursement-value: updated-value})
        )
        
        (ok true)
    )
)

;; Admin Functions
(define-public (configure-protocol-commission (updated-commission uint))
    (begin
        (asserts! (is-eq tx-sender protocol-administrator) err-admin-restricted)
        (asserts! (<= updated-commission u1000) err-value-invalid) ;; Max 10%
        (var-set protocol-commission-rate updated-commission)
        (ok true)
    )
)

;; Batch disbursement execution
(define-public (execute-multiple-disbursements (stream-ids (list 10 uint)))
    (ok (map execute-disbursement stream-ids))
)