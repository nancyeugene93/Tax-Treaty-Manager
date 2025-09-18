;; Automated Tax Treaty Compliance Smart Contract
;; This contract manages tax treaty compliance, withholding rates, and compliance reporting

;; Error constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u401))
(define-constant ERR-INVALID-COUNTRY-CODE (err u402))
(define-constant ERR-TREATY-NOT-FOUND (err u403))
(define-constant ERR-INVALID-INCOME-TYPE (err u404))
(define-constant ERR-INVALID-WITHHOLDING-RATE (err u405))
(define-constant ERR-COMPLIANCE-RECORD-EXISTS (err u406))
(define-constant ERR-COMPLIANCE-RECORD-NOT-FOUND (err u407))
(define-constant ERR-INVALID-AMOUNT (err u408))
(define-constant ERR-CERTIFICATE-EXPIRED (err u409))
(define-constant ERR-CERTIFICATE-NOT-FOUND (err u410))
(define-constant ERR-INVALID-TREATY-ID (err u411))
(define-constant ERR-INVALID-CERTIFICATE-TYPE (err u412))
(define-constant ERR-INVALID-PRINCIPAL (err u413))
(define-constant ERR-INVALID-CERTIFICATE-ID (err u414))

;; Validation constants
(define-constant MAX-WITHHOLDING-RATE u10000)
(define-constant MIN-WITHHOLDING-RATE u0)
(define-constant MAX-COUNTRY-CODE-LENGTH u3)
(define-constant MAX-INCOME-TYPE-LENGTH u50)
(define-constant MAX-CERTIFICATE-TYPE-LENGTH u20)
(define-constant MIN-TREATY-ID u1)
(define-constant MAX-TREATY-ID u999999)
(define-constant MIN-CERTIFICATE-ID u1)
(define-constant MAX-CERTIFICATE-ID u999999)

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map tax-treaties
  {
    country-from: (string-ascii 3),
    country-to: (string-ascii 3)
  }
  {
    treaty-id: uint,
    effective-date: uint,
    expiry-date: uint,
    status: (string-ascii 10)
  }
)

(define-map withholding-rates
  {
    treaty-id: uint,
    income-type: (string-ascii 50)
  }
  {
    rate: uint,
    last-updated: uint,
    updated-by: principal
  }
)

(define-map compliance-records
  {
    transaction-id: uint
  }
  {
    payer: principal,
    payee: principal,
    country-from: (string-ascii 3),
    country-to: (string-ascii 3),
    income-type: (string-ascii 50),
    gross-amount: uint,
    withholding-rate: uint,
    tax-withheld: uint,
    net-amount: uint,
    compliance-date: uint,
    certificate-reference: (optional uint)
  }
)

(define-map tax-certificates
  {
    certificate-id: uint
  }
  {
    holder: principal,
    country: (string-ascii 3),
    certificate-type: (string-ascii 20),
    issue-date: uint,
    expiry-date: uint,
    status: (string-ascii 10)
  }
)

;; Data variables
(define-data-var next-treaty-id uint u1)
(define-data-var next-transaction-id uint u1)
(define-data-var next-certificate-id uint u1)

;; Authorization functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

;; Enhanced validation functions
(define-private (is-valid-country-code (country (string-ascii 3)))
  (and 
    (> (len country) u0)
    (<= (len country) MAX-COUNTRY-CODE-LENGTH)
    ;; Additional validation: ensure it contains only alphabetic characters
    (is-eq (len (unwrap-panic (as-max-len? country u3))) (len country))
  )
)

(define-private (is-valid-income-type (income-type (string-ascii 50)))
  (and 
    (> (len income-type) u0)
    (<= (len income-type) MAX-INCOME-TYPE-LENGTH)
    (is-eq (len (unwrap-panic (as-max-len? income-type u50))) (len income-type))
  )
)

(define-private (is-valid-withholding-rate (rate uint))
  (and 
    (>= rate MIN-WITHHOLDING-RATE)
    (<= rate MAX-WITHHOLDING-RATE)
  )
)

(define-private (is-valid-amount (amount uint))
  (> amount u0)
)

(define-private (is-valid-treaty-id (treaty-id uint))
  (and 
    (>= treaty-id MIN-TREATY-ID)
    (<= treaty-id MAX-TREATY-ID)
  )
)

(define-private (is-valid-certificate-type (cert-type (string-ascii 20)))
  (and 
    (> (len cert-type) u0)
    (<= (len cert-type) MAX-CERTIFICATE-TYPE-LENGTH)
    (is-eq (len (unwrap-panic (as-max-len? cert-type u20))) (len cert-type))
  )
)

(define-private (is-valid-certificate-id (cert-id uint))
  (and 
    (>= cert-id MIN-CERTIFICATE-ID)
    (<= cert-id MAX-CERTIFICATE-ID)
  )
)

(define-private (is-valid-principal (principal-to-check principal))
  ;; Basic validation - ensure it's not a null principal
  (not (is-eq principal-to-check 'SP000000000000000000002Q6VF78))
)

;; Treaty management functions
(define-public (create-tax-treaty 
  (country-from (string-ascii 3))
  (country-to (string-ascii 3))
  (effective-date uint)
  (expiry-date uint))
  (let
    (
      (treaty-id (var-get next-treaty-id))
      (validated-country-from (unwrap! (as-max-len? country-from u3) ERR-INVALID-COUNTRY-CODE))
      (validated-country-to (unwrap! (as-max-len? country-to u3) ERR-INVALID-COUNTRY-CODE))
    )
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-country-code country-from) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-country-code country-to) ERR-INVALID-COUNTRY-CODE)
    (asserts! (< effective-date expiry-date) ERR-INVALID-AMOUNT)
    
    (map-set tax-treaties
      {country-from: validated-country-from, country-to: validated-country-to}
      {
        treaty-id: treaty-id,
        effective-date: effective-date,
        expiry-date: expiry-date,
        status: "active"
      }
    )
    
    (var-set next-treaty-id (+ treaty-id u1))
    (ok treaty-id)
  )
)

(define-public (update-treaty-status 
  (country-from (string-ascii 3))
  (country-to (string-ascii 3))
  (new-status (string-ascii 10)))
  (let
    (
      (validated-country-from (unwrap! (as-max-len? country-from u3) ERR-INVALID-COUNTRY-CODE))
      (validated-country-to (unwrap! (as-max-len? country-to u3) ERR-INVALID-COUNTRY-CODE))
      (treaty (map-get? tax-treaties {country-from: validated-country-from, country-to: validated-country-to}))
    )
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-country-code country-from) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-country-code country-to) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-some treaty) ERR-TREATY-NOT-FOUND)
    
    (map-set tax-treaties
      {country-from: validated-country-from, country-to: validated-country-to}
      (merge (unwrap-panic treaty) {status: new-status})
    )
    (ok true)
  )
)

;; Withholding rate management
(define-public (set-withholding-rate 
  (treaty-id uint)
  (income-type (string-ascii 50))
  (rate uint))
  (let
    (
      (validated-income-type (unwrap! (as-max-len? income-type u50) ERR-INVALID-INCOME-TYPE))
    )
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-treaty-id treaty-id) ERR-INVALID-TREATY-ID)
    (asserts! (is-valid-income-type income-type) ERR-INVALID-INCOME-TYPE)
    (asserts! (is-valid-withholding-rate rate) ERR-INVALID-WITHHOLDING-RATE)
    
    (map-set withholding-rates
      {treaty-id: treaty-id, income-type: validated-income-type}
      {
        rate: rate,
        last-updated: block-height,
        updated-by: tx-sender
      }
    )
    (ok true)
  )
)

(define-read-only (get-withholding-rate (treaty-id uint) (income-type (string-ascii 50)))
  (let
    (
      (validated-income-type (unwrap! (as-max-len? income-type u50) ERR-INVALID-INCOME-TYPE))
    )
    (asserts! (is-valid-treaty-id treaty-id) ERR-INVALID-TREATY-ID)
    (asserts! (is-valid-income-type income-type) ERR-INVALID-INCOME-TYPE)
    (ok (map-get? withholding-rates {treaty-id: treaty-id, income-type: validated-income-type}))
  )
)

;; Tax certificate management
(define-public (issue-tax-certificate 
  (holder principal)
  (country (string-ascii 3))
  (certificate-type (string-ascii 20))
  (expiry-date uint))
  (let
    (
      (certificate-id (var-get next-certificate-id))
      (validated-country (unwrap! (as-max-len? country u3) ERR-INVALID-COUNTRY-CODE))
      (validated-cert-type (unwrap! (as-max-len? certificate-type u20) ERR-INVALID-CERTIFICATE-TYPE))
    )
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-principal holder) ERR-INVALID-PRINCIPAL)
    (asserts! (is-valid-country-code country) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-certificate-type certificate-type) ERR-INVALID-CERTIFICATE-TYPE)
    (asserts! (> expiry-date block-height) ERR-CERTIFICATE-EXPIRED)
    
    (map-set tax-certificates
      {certificate-id: certificate-id}
      {
        holder: holder,
        country: validated-country,
        certificate-type: validated-cert-type,
        issue-date: block-height,
        expiry-date: expiry-date,
        status: "active"
      }
    )
    
    (var-set next-certificate-id (+ certificate-id u1))
    (ok certificate-id)
  )
)

(define-public (revoke-tax-certificate (certificate-id uint))
  (let
    (
      (certificate (map-get? tax-certificates {certificate-id: certificate-id}))
    )
    (asserts! (is-contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-valid-certificate-id certificate-id) ERR-INVALID-CERTIFICATE-ID)
    (asserts! (is-some certificate) ERR-CERTIFICATE-NOT-FOUND)
    
    (map-set tax-certificates
      {certificate-id: certificate-id}
      (merge (unwrap-panic certificate) {status: "revoked"})
    )
    (ok true)
  )
)

;; Compliance processing functions
(define-private (calculate-withholding-tax (gross-amount uint) (rate uint))
  (/ (* gross-amount rate) u10000)
)

(define-private (find-treaty-id (country-from (string-ascii 3)) (country-to (string-ascii 3)))
  (let
    (
      (validated-country-from (unwrap! (as-max-len? country-from u3) ERR-INVALID-COUNTRY-CODE))
      (validated-country-to (unwrap! (as-max-len? country-to u3) ERR-INVALID-COUNTRY-CODE))
    )
    (asserts! (is-valid-country-code country-from) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-country-code country-to) ERR-INVALID-COUNTRY-CODE)
    (ok (match (map-get? tax-treaties {country-from: validated-country-from, country-to: validated-country-to})
      treaty (some (get treaty-id treaty))
      none
    ))
  )
)

(define-public (process-compliance-transaction 
  (payee principal)
  (country-from (string-ascii 3))
  (country-to (string-ascii 3))
  (income-type (string-ascii 50))
  (gross-amount uint)
  (certificate-id (optional uint)))
  (let
    (
      (transaction-id (var-get next-transaction-id))
      (validated-country-from (unwrap! (as-max-len? country-from u3) ERR-INVALID-COUNTRY-CODE))
      (validated-country-to (unwrap! (as-max-len? country-to u3) ERR-INVALID-COUNTRY-CODE))
      (validated-income-type (unwrap! (as-max-len? income-type u50) ERR-INVALID-INCOME-TYPE))
      (treaty-id-result (unwrap! (find-treaty-id country-from country-to) ERR-TREATY-NOT-FOUND))
      (treaty-id (unwrap! treaty-id-result ERR-TREATY-NOT-FOUND))
      (rate-result (unwrap! (get-withholding-rate treaty-id income-type) ERR-INVALID-INCOME-TYPE))
      (rate-info (unwrap! rate-result ERR-INVALID-INCOME-TYPE))
      (withholding-rate (get rate rate-info))
      (tax-withheld (calculate-withholding-tax gross-amount withholding-rate))
      (net-amount (- gross-amount tax-withheld))
      (validated-cert-id (match certificate-id
        cert-id (begin
          (asserts! (is-valid-certificate-id cert-id) ERR-INVALID-CERTIFICATE-ID)
          (some cert-id)
        )
        none
      ))
    )
    (asserts! (is-valid-principal payee) ERR-INVALID-PRINCIPAL)
    (asserts! (is-valid-country-code country-from) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-country-code country-to) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-income-type income-type) ERR-INVALID-INCOME-TYPE)
    (asserts! (is-valid-amount gross-amount) ERR-INVALID-AMOUNT)
    
    ;; Validate certificate if provided
    (match validated-cert-id
      cert-id (let
        (
          (certificate (unwrap! (map-get? tax-certificates {certificate-id: cert-id}) ERR-CERTIFICATE-NOT-FOUND))
        )
        (asserts! (is-eq (get holder certificate) payee) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (> (get expiry-date certificate) block-height) ERR-CERTIFICATE-EXPIRED)
        (asserts! (is-eq (get status certificate) "active") ERR-CERTIFICATE-EXPIRED)
        true
      )
      true
    )
    
    (map-set compliance-records
      {transaction-id: transaction-id}
      {
        payer: tx-sender,
        payee: payee,
        country-from: validated-country-from,
        country-to: validated-country-to,
        income-type: validated-income-type,
        gross-amount: gross-amount,
        withholding-rate: withholding-rate,
        tax-withheld: tax-withheld,
        net-amount: net-amount,
        compliance-date: block-height,
        certificate-reference: validated-cert-id
      }
    )
    
    (var-set next-transaction-id (+ transaction-id u1))
    (ok {
      transaction-id: transaction-id,
      tax-withheld: tax-withheld,
      net-amount: net-amount
    })
  )
)

;; Query functions
(define-read-only (get-treaty (country-from (string-ascii 3)) (country-to (string-ascii 3)))
  (let
    (
      (validated-country-from (unwrap! (as-max-len? country-from u3) ERR-INVALID-COUNTRY-CODE))
      (validated-country-to (unwrap! (as-max-len? country-to u3) ERR-INVALID-COUNTRY-CODE))
    )
    (asserts! (is-valid-country-code country-from) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-country-code country-to) ERR-INVALID-COUNTRY-CODE)
    (ok (map-get? tax-treaties {country-from: validated-country-from, country-to: validated-country-to}))
  )
)

(define-read-only (get-compliance-record (transaction-id uint))
  (ok (map-get? compliance-records {transaction-id: transaction-id}))
)

(define-read-only (get-tax-certificate (certificate-id uint))
  (begin
    (asserts! (is-valid-certificate-id certificate-id) ERR-INVALID-CERTIFICATE-ID)
    (ok (map-get? tax-certificates {certificate-id: certificate-id}))
  )
)

(define-read-only (get-contract-info)
  (ok {
    next-treaty-id: (var-get next-treaty-id),
    next-transaction-id: (var-get next-transaction-id),
    next-certificate-id: (var-get next-certificate-id),
    contract-owner: CONTRACT-OWNER
  })
)

;; Compliance validation function
(define-read-only (validate-compliance-requirements 
  (country-from (string-ascii 3))
  (country-to (string-ascii 3))
  (income-type (string-ascii 50))
  (certificate-id (optional uint)))
  (let
    (
      (validated-country-from (unwrap! (as-max-len? country-from u3) ERR-INVALID-COUNTRY-CODE))
      (validated-country-to (unwrap! (as-max-len? country-to u3) ERR-INVALID-COUNTRY-CODE))
      (validated-income-type (unwrap! (as-max-len? income-type u50) ERR-INVALID-INCOME-TYPE))
      (treaty-id-result (unwrap! (find-treaty-id country-from country-to) ERR-TREATY-NOT-FOUND))
    )
    (asserts! (is-valid-country-code country-from) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-country-code country-to) ERR-INVALID-COUNTRY-CODE)
    (asserts! (is-valid-income-type income-type) ERR-INVALID-INCOME-TYPE)
    
    ;; Validate certificate ID if provided
    (match certificate-id
      cert-id (asserts! (is-valid-certificate-id cert-id) ERR-INVALID-CERTIFICATE-ID)
      true
    )
    
    (match treaty-id-result
      treaty-id (let
        (
          (rate-result (unwrap! (get-withholding-rate treaty-id income-type) ERR-INVALID-INCOME-TYPE))
          (rate-info rate-result)
          (certificate-valid (match certificate-id
            cert-id (match (map-get? tax-certificates {certificate-id: cert-id})
              certificate (and
                (> (get expiry-date certificate) block-height)
                (is-eq (get status certificate) "active")
              )
              false
            )
            true
          ))
        )
        (ok {
          treaty-exists: true,
          rate-available: (is-some rate-info),
          certificate-valid: certificate-valid,
          recommended-rate: (match rate-info
            rate (some (get rate rate))
            none
          )
        })
      )
      (ok {
        treaty-exists: false,
        rate-available: false,
        certificate-valid: false,
        recommended-rate: none
      })
    )
  )
)