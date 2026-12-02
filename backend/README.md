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

- `RAZORPAY_KEY_ID` (`rzp_test_YAZLh21TJ1Cfwx`) is used in both the backend and Flutter client (`lib/services/api_config.dart`).
- `RAZORPAY_KEY_SECRET` stays strictly in `backend/.env` and is used to:
  1. Create Razorpay orders via `POST https://api.razorpay.com/v1/orders`.
  2. Verify payment signatures via HMAC-SHA256 in `POST /api/orders/verify` before marking an order `PAID` and `CONFIRMED` in MySQL.

## Demo Account

- Email: `demo@foodapp.com`
- Password: `password123`
