# Optional writing bridge interface

This repository contains the iOS client only. It does not contain or deploy a hosted AI backend, API key, bearer token or default endpoint.

Use a trusted HTTPS server ending in `/api/write`, a separate 43-character base64url device token, and appropriate request limits, expiry, access controls, privacy review and provider safety mechanisms. Store the model provider key on the server. Pair the host and extension using the app's explicit setup transfer; the clipboard setup expires after 60 seconds and is read only on the keyboard's explicit Paste setup action. Full Access is required for network writing, not ordinary offline typing.

The v2 writing contract makes one POST per deliberately confirmed action:

```json
{"version":2,"action":"general","text":"An invented sample sentence."}
```

Allowed actions: `general`, `casual`, `formal`, `shorten`, `expand`, `continue`.

Headers: `Authorization: Bearer <your device token>`, `Content-Type: application/json`, `Accept: application/json`, `X-AK-User-Confirmed: yes`. For a free fictional-text demo also send `X-AK-Demo-Text: synthetic-only`.

Successful v2 response:

```json
{"version":2,"candidates":["An original alternative."]}
```

Return at most 10 genuine, distinct candidates; do not fabricate alternatives or automatically reissue requests. A continuation is a suffix, not a full replacement passage. The client validates the shape and limits; it does not silently insert results. Bound source and response sizes, require consent, preserve original meaning, reject unsafe redirects and avoid logging user text or secrets.

Use only fictional and non-sensitive data with an unpaid demo service; operators must comply with their actual model provider's privacy/usage terms. Model access and limits are not included with this app. Configure your own server, rotate tokens when necessary and disconnect on the keyboard to revoke the local pairing. A provider's paid consumer subscription does not establish API project entitlements.
