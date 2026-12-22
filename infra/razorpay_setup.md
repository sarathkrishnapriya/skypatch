# SkyPatch Razorpay Setup Guide (₹0/mo — Test Mode Free)

Your Supabase Edge Function [`billing-webhook`](../supabase/functions/billing-webhook/index.ts) is already built and verifies `X-Razorpay-Signature` (HMAC-SHA256).

## 1. Create Plans in Razorpay Dashboard (Test Mode)
Go to **Razorpay Dashboard → Subscriptions → Plans → + New Plan** and create:

| Plan Name | Amount (INR) | Billing Period | `notes.plan` value | Monthly Downloads |
| :--- | :---: | :---: | :--- | :---: |
| SkyPatch Starter | **₹749** | Monthly | `starter` | 250,000 |
| SkyPatch Pro | **₹2,499** | Monthly | `pro` | 1,000,000 |
| SkyPatch Team | **₹6,599** | Monthly | `team` | 5,000,000 |
| SkyPatch Enterprise | **₹20,999** | Monthly | `enterprise` | Unlimited |

## 2. Configure Webhook
Go to **Razorpay Dashboard → Account & Settings → Webhooks → + Add New Webhook**:

- **Webhook URL:**
  ```text
  https://degpgymvcitxtuvmzysu.supabase.co/functions/v1/billing-webhook
  ```
- **Secret:** Pick a strong random string (save it in `infra/.env` as `RAZORPAY_WEBHOOK_SECRET`).
- **Active Events:**
  - `subscription.charged`
  - `subscription.activated`
  - `subscription.cancelled`
  - `subscription.halted`
  - `payment.captured`

## 3. Set Secret & Deploy Function
```powershell
npx supabase secrets set RAZORPAY_WEBHOOK_SECRET=YOUR_SECRET --project-ref degpgymvcitxtuvmzysu
npx supabase functions deploy billing-webhook --no-verify-jwt --use-api --project-ref degpgymvcitxtuvmzysu
```

## 4. Required Metadata When Creating a Subscription
Pass these two keys in Razorpay `notes` so the webhook updates the right organization:

```json
{
  "org_id": "00000000-0000-4000-8000-000000000001",
  "plan": "pro"
}
```

