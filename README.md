# FreshBites — Flutter Food Ordering App

A full-stack food ordering application built with **Flutter**, **Provider** state management, **`flutter_screenutil`** responsive layouts, a **Node.js + MySQL** REST API, **Razorpay Test Mode** payment verification, and backend-triggered **SMTP order-confirmation emails**.

---

## Features

- **Authentication & FCM Device Token Persistence**
  - Login and Registration screens with form validation (`Name`, `Email`, `10-digit Mobile`, `Password`).
  - Newly registered accounts redirect to the Login screen to sign in with credentials.
  - Device registration tokens (`FcmService`) are persisted to MySQL (`users.fcm_token`) on login/signup and via `POST /api/users/fcm-token`.
- **Dynamic Food Listing (`GET /api/foods`)**
  - Fetches menu items from the REST API (Paneer Burger ₹149, Veg Pizza ₹249, Paneer Roll ₹129, Veg Thali ₹199) with search and category filters.
- **Cart & State Management (`Provider`)**
  - `AuthProvider`, `FoodProvider`, `CartProvider`, and `OrderProvider` managed with `MultiProvider`.
  - Add to cart, increment/decrement quantity, remove/clear items, subtotal, delivery fee (free at ₹299+, otherwise ₹30), and order total.
- **Responsive UI (`flutter_screenutil`)**
  - Configured with `ScreenUtilInit(designSize: Size(390, 844))` and adaptive list/grid layouts across mobile, web, and desktop viewports.
- **Checkout & Razorpay Test Mode**
  - Delivery form validation (`Name`, `Mobile`, `Address`, `6-digit Pincode`).
  - `POST /api/orders/create` creates a Razorpay order on the backend (`api.razorpay.com/v1/orders`) and stores a `PENDING` order in MySQL.
  - Opens **Razorpay Checkout** (`razorpay_flutter` on Android/iOS, `checkout.js` on Flutter Web, and `RazorpayTestSheet` fallback on desktop/offline/tests).
  - Orders transition to `PAID` / `CONFIRMED` in MySQL **only after** `POST /api/orders/verify` verifies the payment signature (`HMAC-SHA256`).
- **Backend SMTP Order-Confirmation Email**
  - Triggered strictly from the backend (`nodemailer`) after payment verification—no SMTP credentials are stored in the Flutter app.
  - Sends Order ID, Amount, Payment Status, Payment ID, items, and delivery address to the customer's email (uses configured SMTP credentials in `backend/.env`, or Ethereal test SMTP when `SMTP_USER` / `SMTP_PASS` are empty).
- **Order History & Order Details**
  - Loads user orders via `GET /api/orders?user_id=...` displaying Order ID, Amount, Payment Status, Order Status, and itemized order details.
- **Automatic In-App Dummy REST API Fallback**
  - If the Node.js backend is not running locally, `ApiService` seamlessly falls back to `DummyHttpClient` (`http.BaseClient`) so all screens remain testable.

---

## Project Structure

```text
food_ordering/
├── backend/
│   ├── .env.example        # Environment template (DB, Razorpay, SMTP)
│   ├── package.json        # mysql2, dotenv, nodemailer
│   ├── schema.sql          # MySQL schema & seed data
│   └── server.js           # Node.js HTTP + MySQL + Razorpay + SMTP API
├── lib/
│   ├── main.dart
│   ├── models/             # UserModel, FoodItem, CartItem, OrderModel
│   ├── providers/          # AuthProvider, FoodProvider, CartProvider, OrderProvider
│   ├── screens/            # Login, Signup, Home, Cart, Checkout, Confirmation, Orders, Details
│   ├── services/           # ApiConfig, ApiService, DummyHttpClient, FcmService, Razorpay Web
│   └── widgets/            # FoodImage
└── test/
    └── widget_test.dart    # Unit + end-to-end Provider & Dummy API tests
```

---

## Setup & Running Locally

### 1. MySQL & Backend API

1. Start **MySQL** on `127.0.0.1:3306` (e.g., via XAMPP Control Panel).
2. Create `backend/.env` from `backend/.env.example` and fill in your credentials:
   ```env
   PORT=3000

   DB_HOST=127.0.0.1
   DB_PORT=3306
   DB_USER=root
   DB_PASSWORD=

   DB_NAME=food_ordering_db

   RAZORPAY_KEY_ID=rzp_test_your_key_id
   RAZORPAY_KEY_SECRET=your_razorpay_key_secret

   SMTP_HOST=smtp.gmail.com
   SMTP_PORT=465
   SMTP_SECURE=true
   SMTP_USER=your_email@gmail.com
   SMTP_PASS=your_app_password
   SMTP_FROM=FreshBites <your_email@gmail.com>
   ```
   > **Note:** `backend/.env` is ignored by `.gitignore` and never committed.
3. Install dependencies and start the server (`server.js` auto-creates `food_ordering_db`, tables, and seed data on startup):
   ```bash
   cd backend
   npm install
   node server.js
   ```
   Verify the API at `http://localhost:3000/api`.

### 2. Flutter App

```bash
flutter pub get
flutter run
```

- **Android Emulator:** connects to `http://10.0.2.2:3000/api` automatically.
- **Physical Android Device (USB):** run `adb reverse tcp:3000 tcp:3000` before `flutter run` (or pass `--dart-define=API_BASE_URL=http://<YOUR_LAN_IP>:3000/api`).
- **Web / Desktop:** connects to `http://localhost:3000/api`.

### Demo Account

- **Email:** `demo@foodapp.com`
- **Password:** `password123`

---

## API Endpoints

| Method | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/api` | API status, database name, and table row counts |
| `GET` | `/api/health` | Health check (`mysql` & Razorpay configuration status) |
| `POST` | `/api/auth/register` | Register a new user (stores optional `fcm_token`) |
| `POST` | `/api/auth/login` | Authenticate user and update `fcm_token` |
| `POST` | `/api/users/fcm-token` | Save/update device FCM token for a user |
| `GET` | `/api/foods` | Fetch menu items |
| `POST` | `/api/orders/create` | Create pending order & Razorpay order ID |
| `POST` | `/api/orders/verify` | Verify payment signature, confirm order, trigger SMTP email |
| `POST` | `/api/orders/fail` | Mark pending order as `FAILED` / `CANCELLED` |
| `GET` | `/api/orders?user_id=...` | Fetch order history for a user |
| `GET` | `/api/orders/:orderId` | Fetch single order details |

---

## Verification

```bash
flutter analyze
flutter test
```
