;; case-manager
;; Comprehensive legal case lifecycle management system

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_CASE_EXISTS (err u201))
(define-constant ERR_CASE_NOT_FOUND (err u202))
(define-constant ERR_INVALID_STATUS (err u203))
(define-constant ERR_INVALID_TYPE (err u204))
(define-constant ERR_INVALID_PARTICIPANT (err u205))
(define-constant ERR_CASE_CLOSED (err u206))
(define-constant ERR_HEARING_NOT_FOUND (err u207))
(define-constant ERR_INVALID_DATE (err u208))
(define-constant ERR_RULING_EXISTS (err u209))

;; Case type constants
(define-constant TYPE_CRIMINAL u1)
(define-constant TYPE_CIVIL u2)
(define-constant TYPE_FAMILY u3)
(define-constant TYPE_ADMINISTRATIVE u4)
(define-constant TYPE_APPEALS u5)

;; Case status constants
(define-constant STATUS_FILED u1)
(define-constant STATUS_ACTIVE u2)
(define-constant STATUS_PENDING u3)
(define-constant STATUS_TRIAL u4)
(define-constant STATUS_CLOSED u5)
(define-constant STATUS_APPEALED u6)

;; Hearing type constants
(define-constant HEARING_PRELIMINARY u1)
(define-constant HEARING_ARRAIGNMENT u2)
(define-constant HEARING_MOTION u3)
(define-constant HEARING_TRIAL u4)
(define-constant HEARING_SENTENCING u5)

;; Priority levels
(define-constant PRIORITY_LOW u1)
(define-constant PRIORITY_MEDIUM u2)
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_URGENT u4)

;; data vars
(define-data-var case-counter uint u0)
(define-data-var hearing-counter uint u0)
(define-data-var ruling-counter uint u0)
(define-data-var motion-counter uint u0)

;; data maps
;; Comprehensive case information
(define-map cases
    { case-id: uint }
    {
        case-number: (string-ascii 50),
        case-type: uint,
        title: (string-ascii 200),
        description: (string-ascii 1000),
        plaintiff: principal,
        defendant: principal,
        assigned-judge: principal,
        court-clerk: principal,
        filing-date: uint,
        status: uint,
        priority: uint,
        estimated-duration: uint,
        jurisdiction: (string-ascii 100),
        category: (string-ascii 100),
        confidential: bool,
        sealed: bool,
        metadata: (string-ascii 500)
    }
)

;; Case timeline and milestones
(define-map case-timeline
    { case-id: uint, event-id: uint }
    {
        event-type: (string-ascii 100),
        description: (string-ascii 500),
        timestamp: uint,
        responsible-party: principal,
        documents: (list 5 (string-ascii 100)),
        public: bool
    }
)

;; Court hearings and proceedings
(define-map hearings
    { hearing-id: uint }
    {
        case-id: uint,
        hearing-type: uint,
        title: (string-ascii 200),
        scheduled-date: uint,
        start-time: uint,
        duration: uint,
        location: (string-ascii 200),
        judge: principal,
        court-reporter: principal,
        status: (string-ascii 50),
        attendees: (list 10 principal),
        notes: (string-ascii 1000),
        recording-hash: (string-ascii 64)
    }
)

;; Legal motions and requests
(define-map motions
    { motion-id: uint }
    {
        case-id: uint,
        filed-by: principal,
        motion-type: (string-ascii 100),
        title: (string-ascii 200),
        description: (string-ascii 1000),
        filing-date: uint,
        hearing-date: uint,
        status: (string-ascii 50),
        ruling: (string-ascii 500),
        documents: (list 5 (string-ascii 100))
    }
)

;; Court rulings and decisions
(define-map rulings
    { ruling-id: uint }
    {
        case-id: uint,
        judge: principal,
        ruling-type: (string-ascii 100),
        decision: (string-ascii 1000),
        reasoning: (string-ascii 2000),
        date-issued: uint,
        effective-date: uint,
        appealable: bool,
        final: bool,
        precedent: bool,
        citation: (string-ascii 200)
    }
)

;; Case settlements and agreements
(define-map settlements
    { case-id: uint }
    {
        settlement-amount: uint,
        terms: (string-ascii 1000),
        agreed-date: uint,
        approved-by-court: bool,
        approval-date: uint,
        confidential: bool,
        parties-agreed: (list 5 principal)
    }
)

;; Case statistics and metrics
(define-map case-metrics
    { case-id: uint }
    {
        total-hearings: uint,
        total-motions: uint,
        total-evidence: uint,
        days-active: uint,
        last-activity: uint,
        complexity-score: uint,
        cost-estimate: uint
    }
)

;; Court calendar and scheduling
(define-map court-calendar
    { date: uint, court-room: uint }
    {
        scheduled-cases: (list 5 uint),
        available-slots: uint,
        judge-assigned: principal,
        special-session: bool
    }
)

;; private functions
;; Verify case exists and is accessible
(define-private (case-exists-and-accessible (case-id uint) (accessor principal))
    (match (map-get? cases { case-id: case-id })
        case-data
        (let
            (
                (is-confidential (get confidential case-data))
                (is-sealed (get sealed case-data))
                (assigned-judge (get assigned-judge case-data))
                (plaintiff (get plaintiff case-data))
                (defendant (get defendant case-data))
                (court-clerk (get court-clerk case-data))
            )
            (and
                (not is-sealed)
                (or
                    (not is-confidential)
                    (or (is-eq accessor assigned-judge)
                        (or (is-eq accessor plaintiff)
                            (or (is-eq accessor defendant)
                                (is-eq accessor court-clerk)
                            )
                        )
                    )
                )
            )
        )
        false
    )
)

;; Check if user is authorized for case management
(define-private (is-case-manager (case-id uint) (user principal))
    (match (map-get? cases { case-id: case-id })
        case-data
        (or
            (is-eq user (get assigned-judge case-data))
            (is-eq user (get court-clerk case-data))
        )
        false
    )
)

;; Add timeline event
(define-private (add-timeline-event 
    (case-id uint) 
    (event-type (string-ascii 100)) 
    (description (string-ascii 500)) 
    (responsible-party principal)
    (public bool)
)
    (let
        (
            (event-id (+ (var-get hearing-counter) u1))
            (current-time burn-block-height)
        )
        (map-set case-timeline
            { case-id: case-id, event-id: event-id }
            {
                event-type: event-type,
                description: description,
                timestamp: current-time,
                responsible-party: responsible-party,
                documents: (list),
                public: public
            }
        )
        (ok event-id)
    )
)

;; Update case metrics
(define-private (update-case-metrics (case-id uint))
    (let
        (
            (current-time burn-block-height)
        )
        (match (map-get? case-metrics { case-id: case-id })
            existing-metrics
            (map-set case-metrics
                { case-id: case-id }
                (merge existing-metrics { last-activity: current-time })
            )
            (map-set case-metrics
                { case-id: case-id }
                {
                    total-hearings: u0,
                    total-motions: u0,
                    total-evidence: u0,
                    days-active: u1,
                    last-activity: current-time,
                    complexity-score: u1,
                    cost-estimate: u0
                }
            )
        )
        (ok true)
    )
)

;; Validate case status transition
(define-private (is-valid-status-transition (current-status uint) (new-status uint))
    (or
        (and (is-eq current-status STATUS_FILED) (is-eq new-status STATUS_ACTIVE))
        (and (is-eq current-status STATUS_ACTIVE) (is-eq new-status STATUS_PENDING))
        (and (is-eq current-status STATUS_PENDING) (is-eq new-status STATUS_TRIAL))
        (and (is-eq current-status STATUS_TRIAL) (is-eq new-status STATUS_CLOSED))
        (and (is-eq current-status STATUS_CLOSED) (is-eq new-status STATUS_APPEALED))
    )
)

;; public functions
;; Create new case
(define-public (create-case
    (case-number (string-ascii 50))
    (case-type uint)
    (title (string-ascii 200))
    (description (string-ascii 1000))
    (plaintiff principal)
    (defendant principal)
    (assigned-judge principal)
    (jurisdiction (string-ascii 100))
    (priority uint)
    (confidential bool)
)
    (let
        (
            (creator tx-sender)
            (case-id (+ (var-get case-counter) u1))
            (current-time burn-block-height)
        )
        (asserts! (or (is-eq creator CONTRACT_OWNER) (is-eq creator assigned-judge)) ERR_UNAUTHORIZED)
        (asserts! (and (>= case-type TYPE_CRIMINAL) (<= case-type TYPE_APPEALS)) ERR_INVALID_TYPE)
        (asserts! (and (>= priority PRIORITY_LOW) (<= priority PRIORITY_URGENT)) ERR_INVALID_STATUS)
        
        (map-set cases
            { case-id: case-id }
            {
                case-number: case-number,
                case-type: case-type,
                title: title,
                description: description,
                plaintiff: plaintiff,
                defendant: defendant,
                assigned-judge: assigned-judge,
                court-clerk: creator,
                filing-date: current-time,
                status: STATUS_FILED,
                priority: priority,
                estimated-duration: u30,
                jurisdiction: jurisdiction,
                category: "General",
                confidential: confidential,
                sealed: false,
                metadata: ""
            }
        )
        
        (unwrap-panic (add-timeline-event case-id "CASE_FILED" "Case filed in court system" creator (not confidential)))
        (unwrap-panic (update-case-metrics case-id))
        (var-set case-counter case-id)
        (ok case-id)
    )
)

;; Update case status
(define-public (update-case-status (case-id uint) (new-status uint) (reason (string-ascii 500)))
    (let
        (
            (updater tx-sender)
        )
        (match (map-get? cases { case-id: case-id })
            case-data
            (begin
                (asserts! (is-case-manager case-id updater) ERR_UNAUTHORIZED)
                (asserts! (is-valid-status-transition (get status case-data) new-status) ERR_INVALID_STATUS)
                (asserts! (not (get sealed case-data)) ERR_CASE_CLOSED)
                
                (map-set cases
                    { case-id: case-id }
                    (merge case-data { status: new-status })
                )
                
                (unwrap-panic (add-timeline-event case-id "STATUS_UPDATED" reason updater true))
                (unwrap-panic (update-case-metrics case-id))
                (ok true)
            )
            ERR_CASE_NOT_FOUND
        )
    )
)

;; Schedule hearing
(define-public (schedule-hearing
    (case-id uint)
    (hearing-type uint)
    (title (string-ascii 200))
    (scheduled-date uint)
    (duration uint)
    (location (string-ascii 200))
)
    (let
        (
            (scheduler tx-sender)
            (hearing-id (+ (var-get hearing-counter) u1))
        )
        (asserts! (case-exists-and-accessible case-id scheduler) ERR_CASE_NOT_FOUND)
        (asserts! (is-case-manager case-id scheduler) ERR_UNAUTHORIZED)
        (asserts! (and (>= hearing-type HEARING_PRELIMINARY) (<= hearing-type HEARING_SENTENCING)) ERR_INVALID_TYPE)
        (asserts! (> scheduled-date burn-block-height) ERR_INVALID_DATE)
        
        (match (map-get? cases { case-id: case-id })
            case-data
            (begin
                (map-set hearings
                    { hearing-id: hearing-id }
                    {
                        case-id: case-id,
                        hearing-type: hearing-type,
                        title: title,
                        scheduled-date: scheduled-date,
                        start-time: u0,
                        duration: duration,
                        location: location,
                        judge: (get assigned-judge case-data),
                        court-reporter: tx-sender,
                        status: "SCHEDULED",
                        attendees: (list),
                        notes: "",
                        recording-hash: ""
                    }
                )
                
                (unwrap-panic (add-timeline-event case-id "HEARING_SCHEDULED" title scheduler true))
                (var-set hearing-counter hearing-id)
                (ok hearing-id)
            )
            ERR_CASE_NOT_FOUND
        )
    )
)

;; File motion
(define-public (file-motion
    (case-id uint)
    (motion-type (string-ascii 100))
    (title (string-ascii 200))
    (description (string-ascii 1000))
    (hearing-date uint)
)
    (let
        (
            (filer tx-sender)
            (motion-id (+ (var-get motion-counter) u1))
            (current-time burn-block-height)
        )
        (asserts! (case-exists-and-accessible case-id filer) ERR_CASE_NOT_FOUND)
        (asserts! (> hearing-date current-time) ERR_INVALID_DATE)
        
        (map-set motions
            { motion-id: motion-id }
            {
                case-id: case-id,
                filed-by: filer,
                motion-type: motion-type,
                title: title,
                description: description,
                filing-date: current-time,
                hearing-date: hearing-date,
                status: "FILED",
                ruling: "",
                documents: (list)
            }
        )
        
        (unwrap-panic (add-timeline-event case-id "MOTION_FILED" title filer true))
        (var-set motion-counter motion-id)
        (ok motion-id)
    )
)

;; Issue court ruling
(define-public (issue-ruling
    (case-id uint)
    (ruling-type (string-ascii 100))
    (decision (string-ascii 1000))
    (reasoning (string-ascii 2000))
    (effective-date uint)
    (appealable bool)
    (final bool)
)
    (let
        (
            (judge tx-sender)
            (ruling-id (+ (var-get ruling-counter) u1))
            (current-time burn-block-height)
        )
        (match (map-get? cases { case-id: case-id })
            case-data
            (begin
                (asserts! (is-eq judge (get assigned-judge case-data)) ERR_UNAUTHORIZED)
                (asserts! (>= effective-date current-time) ERR_INVALID_DATE)
                
                (map-set rulings
                    { ruling-id: ruling-id }
                    {
                        case-id: case-id,
                        judge: judge,
                        ruling-type: ruling-type,
                        decision: decision,
                        reasoning: reasoning,
                        date-issued: current-time,
                        effective-date: effective-date,
                        appealable: appealable,
                        final: final,
                        precedent: false,
                        citation: ""
                    }
                )
                
                (unwrap-panic (add-timeline-event case-id "RULING_ISSUED" "Court ruling has been issued" judge true))
                (var-set ruling-counter ruling-id)
                
                (if final
                    (map-set cases
                        { case-id: case-id }
                        (merge case-data { status: STATUS_CLOSED })
                    )
                    true
                )
                
                (ok ruling-id)
            )
            ERR_CASE_NOT_FOUND
        )
    )
)

;; Seal case (restrict access)
(define-public (seal-case (case-id uint) (seal-reason (string-ascii 500)))
    (let
        (
            (sealer tx-sender)
        )
        (match (map-get? cases { case-id: case-id })
            case-data
            (begin
                (asserts! (or (is-eq sealer CONTRACT_OWNER) (is-eq sealer (get assigned-judge case-data))) ERR_UNAUTHORIZED)
                
                (map-set cases
                    { case-id: case-id }
                    (merge case-data { sealed: true })
                )
                
                (unwrap-panic (add-timeline-event case-id "CASE_SEALED" seal-reason sealer false))
                (ok true)
            )
            ERR_CASE_NOT_FOUND
        )
    )
)

;; read only functions
(define-read-only (get-case (case-id uint))
    (map-get? cases { case-id: case-id })
)

(define-read-only (get-hearing (hearing-id uint))
    (map-get? hearings { hearing-id: hearing-id })
)

(define-read-only (get-motion (motion-id uint))
    (map-get? motions { motion-id: motion-id })
)

(define-read-only (get-ruling (ruling-id uint))
    (map-get? rulings { ruling-id: ruling-id })
)

(define-read-only (get-case-timeline (case-id uint) (event-id uint))
    (map-get? case-timeline { case-id: case-id, event-id: event-id })
)

(define-read-only (get-case-metrics (case-id uint))
    (map-get? case-metrics { case-id: case-id })
)

(define-read-only (get-case-count)
    (var-get case-counter)
)

(define-read-only (is-case-sealed (case-id uint))
    (match (map-get? cases { case-id: case-id })
        case-data
        (get sealed case-data)
        false
    )
)

(define-read-only (get-case-status (case-id uint))
    (match (map-get? cases { case-id: case-id })
        case-data
        (ok (get status case-data))
        ERR_CASE_NOT_FOUND
    )
)
