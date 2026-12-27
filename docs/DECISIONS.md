
## 2026-12-27 • Device enrollment

A copied installation ID or an old scene must not authorize a device. Use one non-synchronizing, unlocked-only Ed25519 key per app installation and account profile. Only its public digest identifies a device. Sign the endpoint, nonce, namespace and scene for the account authority and recheck the active session after each network hop. The issuer is authoritative for the account. Reinstall changes a non-secret installation marker. A locked keychain or refused enrollment must fail closed. Rejected vendor IDs, session-only enrollment and automatic key replacement on refusal, which could undo revocation. No app attestation or protection against a compromised unlocked host is claimed.
