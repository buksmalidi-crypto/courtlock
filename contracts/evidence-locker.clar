;; evidence-locker
;; Immutable evidence storage system for secure legal proceedings

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_EVIDENCE_EXISTS (err u101))
(define-constant ERR_EVIDENCE_NOT_FOUND (err u102))
(define-constant ERR_INVALID_ROLE (err u103))
(define-constant ERR_CASE_NOT_FOUND (err u104))
(define-constant ERR_INVALID_HASH (err u105))
(define-constant ERR_ACCESS_DENIED (err u106))
(define-constant ERR_EVIDENCE_SEALED (err u107))
(define-constant ERR_INVALID_PARTICIPANT (err u108))

;; Role constants
(define-constant ROLE_JUDGE u1)
(define-constant ROLE_ATTORNEY u2)
(define-constant ROLE_CLERK u3)
(define-constant ROLE_INVESTIGATOR u4)
(define-constant ROLE_WITNESS u5)

;; Evidence type constants
(define-constant TYPE_DOCUMENT u1)
(define-constant TYPE_FORENSIC u2)
(define-constant TYPE_TESTIMONY u3)
(define-constant TYPE_DIGITAL u4)
(define-constant TYPE_PHYSICAL u5)

;; Evidence status constants
(define-constant STATUS_SUBMITTED u1)
(define-constant STATUS_VERIFIED u2)
(define-constant STATUS_SEALED u3)
(define-constant STATUS_ARCHIVED u4)

;; data vars
(define-data-var evidence-counter uint u0)
(define-data-var access-log-counter uint u0)
(define-data-var participant-counter uint u0)

;; data maps
;; Evidence records with comprehensive metadata
(define-map evidence-records
    { evidence-id: uint }
    {
        case-id: uint,
        submitter: principal,
        evidence-type: uint,
        title: (string-ascii 200),
        description: (string-ascii 1000),
        content-hash: (string-ascii 64),
        file-hash: (string-ascii 64),
        timestamp: uint,
        status: uint,
        chain-of-custody: (list 10 principal),
        access-level: uint,
        sealed: bool,
        metadata: (string-ascii 500)
    }
)

;; Case participants with role-based access
(define-map case-participants
    { case-id: uint, participant: principal }
    {
        role: uint,
        name: (string-ascii 100),
        organization: (string-ascii 100),
        access-level: uint,
        active: bool,
        registration-time: uint
    }
)

;; Evidence access control
(define-map evidence-access
    { evidence-id: uint, accessor: principal }
    {
        access-granted: bool,
        access-time: uint,
        access-reason: (string-ascii 200),
        granted-by: principal
    }
)

;; Chain of custody tracking
(define-map custody-log
    { evidence-id: uint, log-id: uint }
    {
        handler: principal,
        action: (string-ascii 100),
        timestamp: uint,
        notes: (string-ascii 300),
        verification-hash: (string-ascii 64)
    }
)

;; Access audit trail
(define-map access-logs
    { log-id: uint }
    {
        evidence-id: uint,
        accessor: principal,
        access-type: (string-ascii 50),
        timestamp: uint,
        ip-hash: (string-ascii 64),
        success: bool
    }
)

;; Evidence integrity verification
(define-map integrity-checks
    { evidence-id: uint, check-id: uint }
    {
        checker: principal,
        hash-verified: bool,
        timestamp: uint,
        verification-method: (string-ascii 100),
        result: (string-ascii 200)
    }
)

;; private functions
;; Verify user has required role for case
(define-private (has-case-role (case-id uint) (user principal) (required-role uint))
    (match (map-get? case-participants { case-id: case-id, participant: user })
        participant-data
        (and 
            (get active participant-data)
            (>= (get role participant-data) required-role)
        )
        false
    )
)

;; Check if evidence access is permitted
(define-private (can-access-evidence (evidence-id uint) (accessor principal))
    (match (map-get? evidence-records { evidence-id: evidence-id })
        evidence-data
        (let
            (
                (case-id (get case-id evidence-data))
                (access-level (get access-level evidence-data))
                (is-sealed (get sealed evidence-data))
            )
            (and
                (not is-sealed)
                (has-case-role case-id accessor access-level)
            )
        )
        false
    )
)

;; Generate custody log entry
(define-private (add-custody-log (evidence-id uint) (handler principal) (action (string-ascii 100)) (notes (string-ascii 300)))
    (let
        (
            (log-id (+ (var-get access-log-counter) u1))
            (current-time burn-block-height)
            (verification-hash "generated-hash")
        )
        (map-set custody-log
            { evidence-id: evidence-id, log-id: log-id }
            {
                handler: handler,
                action: action,
                timestamp: current-time,
                notes: notes,
                verification-hash: verification-hash
            }
        )
        (var-set access-log-counter log-id)
        (ok log-id)
    )
)

;; Validate evidence hash format
(define-private (is-valid-hash (hash (string-ascii 64)))
    (and
        (> (len hash) u0)
        (<= (len hash) u64)
    )
)

;; Update chain of custody
(define-private (update-custody-chain (evidence-id uint) (new-handler principal))
    (match (map-get? evidence-records { evidence-id: evidence-id })
        evidence-data
        (let
            (
                (current-chain (get chain-of-custody evidence-data))
                (updated-chain (unwrap-panic (as-max-len? (append current-chain new-handler) u10)))
            )
            (map-set evidence-records
                { evidence-id: evidence-id }
                (merge evidence-data { chain-of-custody: updated-chain })
            )
            (ok true)
        )
        (err u404)
    )
)

;; public functions
;; Register case participant with role
(define-public (register-participant 
    (case-id uint) 
    (participant principal) 
    (role uint) 
    (name (string-ascii 100)) 
    (organization (string-ascii 100)) 
    (access-level uint)
)
    (let
        (
            (caller tx-sender)
            (current-time burn-block-height)
        )
        (asserts! (or (is-eq caller CONTRACT_OWNER) (has-case-role case-id caller ROLE_JUDGE)) ERR_UNAUTHORIZED)
        (asserts! (and (>= role ROLE_JUDGE) (<= role ROLE_WITNESS)) ERR_INVALID_ROLE)
        
        (map-set case-participants
            { case-id: case-id, participant: participant }
            {
                role: role,
                name: name,
                organization: organization,
                access-level: access-level,
                active: true,
                registration-time: current-time
            }
        )
        
        (var-set participant-counter (+ (var-get participant-counter) u1))
        (ok participant)
    )
)

;; Submit evidence to the locker
(define-public (submit-evidence
    (case-id uint)
    (evidence-type uint)
    (title (string-ascii 200))
    (description (string-ascii 1000))
    (content-hash (string-ascii 64))
    (file-hash (string-ascii 64))
    (access-level uint)
    (metadata (string-ascii 500))
)
    (let
        (
            (submitter tx-sender)
            (evidence-id (+ (var-get evidence-counter) u1))
            (current-time burn-block-height)
            (initial-chain (list submitter))
        )
        (asserts! (has-case-role case-id submitter ROLE_INVESTIGATOR) ERR_UNAUTHORIZED)
        (asserts! (and (>= evidence-type TYPE_DOCUMENT) (<= evidence-type TYPE_PHYSICAL)) ERR_INVALID_ROLE)
        (asserts! (is-valid-hash content-hash) ERR_INVALID_HASH)
        
        (map-set evidence-records
            { evidence-id: evidence-id }
            {
                case-id: case-id,
                submitter: submitter,
                evidence-type: evidence-type,
                title: title,
                description: description,
                content-hash: content-hash,
                file-hash: file-hash,
                timestamp: current-time,
                status: STATUS_SUBMITTED,
                chain-of-custody: initial-chain,
                access-level: access-level,
                sealed: false,
                metadata: metadata
            }
        )
        
        (unwrap-panic (add-custody-log evidence-id submitter "SUBMITTED" "Evidence initially submitted"))
        (var-set evidence-counter evidence-id)
        (ok evidence-id)
    )
)

;; Verify evidence integrity and authenticity
(define-public (verify-evidence (evidence-id uint) (verification-method (string-ascii 100)))
    (let
        (
            (verifier tx-sender)
            (current-time burn-block-height)
        )
        (match (map-get? evidence-records { evidence-id: evidence-id })
            evidence-data
            (begin
                (asserts! (can-access-evidence evidence-id verifier) ERR_ACCESS_DENIED)
                (asserts! (has-case-role (get case-id evidence-data) verifier ROLE_INVESTIGATOR) ERR_UNAUTHORIZED)
                
                (map-set evidence-records
                    { evidence-id: evidence-id }
                    (merge evidence-data { status: STATUS_VERIFIED })
                )
                
                (unwrap-panic (add-custody-log evidence-id verifier "VERIFIED" "Evidence verified and authenticated"))
                (unwrap-panic (update-custody-chain evidence-id verifier))
                (ok true)
            )
            ERR_EVIDENCE_NOT_FOUND
        )
    )
)

;; Grant access to specific evidence
(define-public (grant-evidence-access 
    (evidence-id uint) 
    (accessor principal) 
    (access-reason (string-ascii 200))
)
    (let
        (
            (grantor tx-sender)
            (current-time burn-block-height)
        )
        (match (map-get? evidence-records { evidence-id: evidence-id })
            evidence-data
            (begin
                (asserts! (has-case-role (get case-id evidence-data) grantor ROLE_JUDGE) ERR_UNAUTHORIZED)
                (asserts! (not (get sealed evidence-data)) ERR_EVIDENCE_SEALED)
                
                (map-set evidence-access
                    { evidence-id: evidence-id, accessor: accessor }
                    {
                        access-granted: true,
                        access-time: current-time,
                        access-reason: access-reason,
                        granted-by: grantor
                    }
                )
                
                (unwrap-panic (add-custody-log evidence-id grantor "ACCESS_GRANTED" access-reason))
                (ok true)
            )
            ERR_EVIDENCE_NOT_FOUND
        )
    )
)

;; Seal evidence (make it read-only)
(define-public (seal-evidence (evidence-id uint) (seal-reason (string-ascii 300)))
    (let
        (
            (sealer tx-sender)
        )
        (match (map-get? evidence-records { evidence-id: evidence-id })
            evidence-data
            (begin
                (asserts! (has-case-role (get case-id evidence-data) sealer ROLE_JUDGE) ERR_UNAUTHORIZED)
                (asserts! (not (get sealed evidence-data)) ERR_EVIDENCE_SEALED)
                
                (map-set evidence-records
                    { evidence-id: evidence-id }
                    (merge evidence-data { 
                        sealed: true,
                        status: STATUS_SEALED 
                    })
                )
                
                (unwrap-panic (add-custody-log evidence-id sealer "SEALED" seal-reason))
                (ok true)
            )
            ERR_EVIDENCE_NOT_FOUND
        )
    )
)

;; Transfer evidence custody
(define-public (transfer-custody (evidence-id uint) (new-custodian principal) (transfer-reason (string-ascii 300)))
    (let
        (
            (transferrer tx-sender)
        )
        (match (map-get? evidence-records { evidence-id: evidence-id })
            evidence-data
            (begin
                (asserts! (can-access-evidence evidence-id transferrer) ERR_ACCESS_DENIED)
                (asserts! (has-case-role (get case-id evidence-data) transferrer ROLE_INVESTIGATOR) ERR_UNAUTHORIZED)
                (asserts! (has-case-role (get case-id evidence-data) new-custodian ROLE_INVESTIGATOR) ERR_INVALID_PARTICIPANT)
                
                (unwrap-panic (update-custody-chain evidence-id new-custodian))
                (unwrap-panic (add-custody-log evidence-id transferrer "TRANSFERRED" transfer-reason))
                (ok true)
            )
            ERR_EVIDENCE_NOT_FOUND
        )
    )
)

;; read only functions
(define-read-only (get-evidence (evidence-id uint))
    (map-get? evidence-records { evidence-id: evidence-id })
)

(define-read-only (get-participant (case-id uint) (participant principal))
    (map-get? case-participants { case-id: case-id, participant: participant })
)

(define-read-only (get-custody-log (evidence-id uint) (log-id uint))
    (map-get? custody-log { evidence-id: evidence-id, log-id: log-id })
)

(define-read-only (get-evidence-access (evidence-id uint) (accessor principal))
    (map-get? evidence-access { evidence-id: evidence-id, accessor: accessor })
)

(define-read-only (get-evidence-count)
    (var-get evidence-counter)
)

(define-read-only (verify-evidence-hash (evidence-id uint) (provided-hash (string-ascii 64)))
    (match (map-get? evidence-records { evidence-id: evidence-id })
        evidence-data
        (is-eq (get content-hash evidence-data) provided-hash)
        false
    )
)

(define-read-only (is-evidence-sealed (evidence-id uint))
    (match (map-get? evidence-records { evidence-id: evidence-id })
        evidence-data
        (get sealed evidence-data)
        false
    )
)
