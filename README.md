# HarvestLock

**HarvestLock** is a decentralized **parametric crop insurance smart contract** designed to protect farmers against weather-related risks. It automates payouts based on predefined weather triggers (rainfall, temperature, and frost) using data from authorized oracles. This removes the need for manual claims and ensures fast, transparent compensation.

---

## Features

### 1. Policy Management

* Farmers can **create insurance policies** by specifying:

  * Location (geographic identifier)
  * Crop type
  * Coverage and premium amounts
  * Coverage duration
  * Weather thresholds (drought, excess rain, frost)
  * Oracle provider
* Policies are time-bound, automatically activated, and tracked in the contract.
* Policyholders may **cancel policies early** and receive prorated refunds.

### 2. Weather Data Integration

* Authorized **oracles** submit weather data (rainfall, temperature, humidity).
* Data is stored on-chain and can be **verified by multiple oracles** to ensure accuracy.
* Weather triggers are automatically checked when new data is submitted.

### 3. Automatic Payouts

* If weather conditions breach thresholds:

  * Payouts are executed automatically to policyholders.
  * Policy status is updated to inactive, and funds are deducted from the risk pool.
* Payout execution requires no manual claim submission.

### 4. Risk Pools

* Premiums contribute to **crop-specific risk pools**.
* Each pool tracks:

  * Total premiums collected
  * Total payouts made
  * Number of active policies
  * Reserve ratio
  * Current balance
* Pools ensure sustainability and fair distribution of funds.

### 5. Oracle Authorization

* Oracles must register before submitting or verifying weather data.
* Only **authorized oracles** can record data.
* Verification requires a second oracle, ensuring decentralization and reducing manipulation risk.

---

## Key Functions

### Policy Functions

* **create-policy(...)** – Create a new insurance policy.
* **cancel-policy(policy-id)** – Cancel an active policy for a partial refund.
* **evaluate-policy(policy-id)** – Manually evaluate triggers using the latest weather data.
* **get-policy(policy-id)** – Retrieve details of a policy.

### Weather Functions

* **submit-weather-data(...)** – Submit new weather data (oracle-only).
* **verify-weather-data(...)** – Verify submitted weather data (requires a second oracle).
* **get-weather-data(location-id, timestamp)** – Fetch weather data for a location.

### Risk Pool Functions

* **get-risk-pool(crop-type)** – Retrieve details of a risk pool.

### Oracle Functions

* **register-oracle(name)** – Register as an oracle provider.
* **check-oracle-authorization(oracle)** – Check if an oracle is authorized.

---

## Error Handling

* Policies and oracles must exist before they can be acted upon.
* Unauthorized access is rejected (e.g., unapproved oracles cannot submit data).
* Duplicate payouts or invalid refunds are prevented.
* Weather data is validated within **tolerance ranges** for accuracy.

---

## Use Case

HarvestLock is ideal for farmers, cooperatives, and agricultural platforms seeking **automatic, claimless insurance payouts**. By relying on transparent, verifiable weather data, it reduces disputes, speeds up compensation, and enhances resilience in agriculture against climate risks.

This system is particularly useful for:

* Protecting crops against **drought, floods, or frost**.
* Enabling **microinsurance** for smallholder farmers.
* Supporting **climate-resilient agriculture** with automated, trustless insurance.
