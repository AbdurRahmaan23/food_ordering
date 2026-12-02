# Food Ordering REST API (Node.js + MySQL + Razorpay Test Mode)

## Setup

1. Ensure MySQL is running locally on `127.0.0.1:3306` (or update `backend/.env` with your MySQL host, user, and password).
2. Install dependencies:
   ```bash
   cd backend
   npm install
   ```
3. (Optional) You can import `backend/schema.sql` manually, or let `server.js` automatically create `food_ordering_db`, all tables (`users`, `foods`, `orders`, `order_items`), and seed data on startup.
4. Start the server:
   ```bash
   node server.js
   ```

## Razorpay Test Mode

- `RAZORPAY_KEY_ID` and `RAZORPAY_KEY_SECRET` are stored strictly in `backend/.env` (excluded from Git via `.gitignore`).
- `RAZORPAY_KEY_SECRET` stays strictly in `backend/.env` and is used to:
  1. Create Razorpay orders via `POST https://api.razorpay.com/v1/orders` and return `razorpay_key_id` to the client at runtime.
  2. Verify payment signatures via HMAC-SHA256 in `POST /api/orders/verify` before marking an order `PAID` and `CONFIRMED` in MySQL.

## SMTP Email Notification

- Configure `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASS`, and `SMTP_FROM` in `backend/.env` (for Gmail, use a 16-character Google App Password).
- If `SMTP_USER` / `SMTP_PASS` are left empty, `server.js` uses `nodemailer.createTestAccount()` (Ethereal SMTP) and logs a preview URL after payment verification.

## Demo Account

- Email: `demo@foodapp.com`
- Password: `password123`
