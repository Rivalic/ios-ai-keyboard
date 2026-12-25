# Privacy and data handling

This is experimental development software, not a hosted service or App Store privacy certification.

- Offline typing and elementary suggestions do not require a server or Full Access. The code has no analytics SDK, default API endpoint, advertising, account creation or embedded credentials.
- The keyboard receives only the text context supplied by iOS for the active field. It does not bypass secure-text, phone-pad or host-app restrictions. Suggestions and undo snapshots are held for the current interaction, not used as typing history.
- Preferences remain local. An optional device token is stored in separate device-only Keychain entries for the host and extension. App Groups are not required for the base configuration and are not enabled by default.
- An explicitly chosen HTTPS endpoint and token, Full Access and per-request confirmation are required for optional writing. Before transmission, the user can review the selected bounded excerpt and destination. No typing is automatically forwarded. Result alternatives remain proposals until Apply/Append; Undo and apply operations require matching document context.
- Setup transfer replaces the local clipboard for at most 60 seconds. Its temporary payload is read only when the user taps Paste setup and reviews the destination. Treat the pairing as sensitive; use your own trusted device. The server bearer itself remains valid until its expiry/revocation.
- The model provider's key belongs on the operator's server, never in the app. Use only invented, non-sensitive data with unpaid/demo AI services. Provider billing, consent, safety, rate limiting, privacy and retention remain the operator's responsibility.
- Disconnect inside the keyboard to remove its local setting; revoking the server token blocks all copies. Removing the host's own setup does not revoke the extension's separate pairing.
