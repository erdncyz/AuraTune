# AuraTune push server

A Cloudflare Worker (free plan) that delivers notifications between friends through Firebase Cloud Messaging. Firebase itself stays on the free Spark plan.

- `src/index.js` checks the sender's Firebase sign-in, reads the event from Firestore with the sender's own rights, and only then sends the push. Who may send what is decided in `firebase/firestore.rules`.
- The D1 database `auratune-push` holds device tokens and the keys of delivered events (`schema.sql`).
- The secret `FCM_SERVICE_ACCOUNT` is the key of `auratune-push@auratune-99fa4.iam.gserviceaccount.com`, which can only send messages.

```bash
npx wrangler deploy
```

Test the Firestore rules from the repository root (needs Java):

```bash
firebase emulators:exec --only firestore --project demo-auratune "node firebase/rules.test.mjs"
```
