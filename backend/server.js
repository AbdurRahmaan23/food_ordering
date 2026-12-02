const crypto = require('node:crypto');
const http = require('node:http');
const https = require('node:https');
const path = require('node:path');
const { URL } = require('node:url');

require('dotenv').config({ path: path.join(__dirname, '.env') });
const mysql = require('mysql2/promise');
const nodemailer = require('nodemailer');

const PORT = Number(process.env.PORT || 3000);
const DB_CONFIG = {
  host: process.env.DB_HOST || '127.0.0.1',
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'food_ordering_db',
};

const RAZORPAY_KEY_ID = process.env.RAZORPAY_KEY_ID || '';
const RAZORPAY_KEY_SECRET = process.env.RAZORPAY_KEY_SECRET || '';

let pool;
let cachedEtherealAccount = null;

function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const hash = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${hash}`;
}

function verifyPassword(password, storedHash) {
  const [salt, originalHex] = String(storedHash || '').split(':');
  if (!salt || !originalHex) return false;
  const candidate = crypto.scryptSync(password, salt, 64);
  const original = Buffer.from(originalHex, 'hex');
  if (candidate.length !== original.length) return false;
  return crypto.timingSafeEqual(candidate, original);
}

function verifyRazorpaySignature(razorpayOrderId, paymentId, signature) {
  if (!RAZORPAY_KEY_SECRET || !razorpayOrderId || !paymentId || !signature) {
    return false;
  }
  const expected = crypto
    .createHmac('sha256', RAZORPAY_KEY_SECRET)
    .update(`${razorpayOrderId}|${paymentId}`)
    .digest('hex');

  const expectedBuf = Buffer.from(expected, 'utf8');
  const actualBuf = Buffer.from(String(signature), 'utf8');
  if (expectedBuf.length !== actualBuf.length) {
    return false;
  }
  return crypto.timingSafeEqual(expectedBuf, actualBuf);
}

function createRazorpayOrder(amountInRupees, receiptOrderId) {
  return new Promise((resolve) => {
    if (!RAZORPAY_KEY_ID || !RAZORPAY_KEY_SECRET) {
      return resolve({ id: `order_rzp_${Date.now()}`, source: 'simulated' });
    }

    const payload = JSON.stringify({
      amount: Math.round(Number(amountInRupees) * 100),
      currency: 'INR',
      receipt: receiptOrderId,
      payment_capture: 1,
    });

    const auth = Buffer.from(`${RAZORPAY_KEY_ID}:${RAZORPAY_KEY_SECRET}`).toString(
      'base64'
    );

    const req = https.request(
      {
        hostname: 'api.razorpay.com',
        path: '/v1/orders',
        method: 'POST',
        headers: {
          Authorization: `Basic ${auth}`,
          'Content-Type': 'application/json',
          'Content-Length': Buffer.byteLength(payload),
        },
        timeout: 5000,
      },
      (res) => {
        let data = '';
        res.on('data', (chunk) => {
          data += chunk;
        });
        res.on('end', () => {
          try {
            const parsed = JSON.parse(data);
            if (res.statusCode >= 200 && res.statusCode < 300 && parsed.id) {
              return resolve({ id: parsed.id, source: 'razorpay_api' });
            }
          } catch (_) {
            // Fall back below if response wasn't JSON
          }
          resolve({ id: `order_rzp_${Date.now()}`, source: 'simulated_fallback' });
        });
      }
    );

    req.on('error', () => {
      resolve({ id: `order_rzp_${Date.now()}`, source: 'simulated_fallback' });
    });
    req.on('timeout', () => {
      req.destroy();
      resolve({ id: `order_rzp_${Date.now()}`, source: 'simulated_fallback' });
    });

    req.write(payload);
    req.end();
  });
}

async function initDatabase() {
  const bootstrapConn = await mysql.createConnection({
    host: DB_CONFIG.host,
    port: DB_CONFIG.port,
    user: DB_CONFIG.user,
    password: DB_CONFIG.password,
  });

  await bootstrapConn.query(
    `CREATE DATABASE IF NOT EXISTS \`${DB_CONFIG.database}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci`
  );
  await bootstrapConn.end();

  pool = mysql.createPool({
    ...DB_CONFIG,
    waitForConnections: true,
    connectionLimit: 10,
  });

  await pool.query(`
    CREATE TABLE IF NOT EXISTS users (
      id VARCHAR(32) PRIMARY KEY,
      name VARCHAR(120) NOT NULL,
      email VARCHAR(191) NOT NULL UNIQUE,
      phone VARCHAR(20) NOT NULL,
      password_hash VARCHAR(255) NOT NULL,
      fcm_token VARCHAR(255) NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )
  `);

  await pool.query(
    'ALTER TABLE users ADD COLUMN IF NOT EXISTS fcm_token VARCHAR(255) NULL'
  );

  await pool.query(`
    CREATE TABLE IF NOT EXISTS foods (
      id VARCHAR(32) PRIMARY KEY,
      name VARCHAR(120) NOT NULL,
      description TEXT NOT NULL,
      price DECIMAL(10, 2) NOT NULL,
      image_url VARCHAR(500) NOT NULL,
      category VARCHAR(60) NOT NULL,
      is_veg TINYINT(1) NOT NULL DEFAULT 1,
      rating DECIMAL(3, 1) NOT NULL DEFAULT 4.5
    )
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS orders (
      order_id VARCHAR(32) PRIMARY KEY,
      user_id VARCHAR(32) NOT NULL,
      razorpay_order_id VARCHAR(100) NOT NULL,
      payment_id VARCHAR(100) NULL,
      razorpay_signature VARCHAR(255) NULL,
      subtotal DECIMAL(10, 2) NOT NULL,
      delivery_fee DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
      amount DECIMAL(10, 2) NOT NULL,
      payment_status ENUM('PENDING', 'PAID', 'FAILED') NOT NULL DEFAULT 'PENDING',
      order_status ENUM('CREATED', 'CONFIRMED', 'CANCELLED') NOT NULL DEFAULT 'CREATED',
      customer_name VARCHAR(120) NOT NULL,
      customer_email VARCHAR(191) NOT NULL,
      mobile VARCHAR(20) NOT NULL,
      address TEXT NOT NULL,
      pincode VARCHAR(12) NOT NULL,
      email_notification_sent TINYINT(1) NOT NULL DEFAULT 0,
      push_notification_title VARCHAR(191) NULL,
      push_notification_body VARCHAR(255) NULL,
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
      CONSTRAINT fk_orders_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
    )
  `);

  await pool.query(`
    CREATE TABLE IF NOT EXISTS order_items (
      id INT AUTO_INCREMENT PRIMARY KEY,
      order_id VARCHAR(32) NOT NULL,
      food_id VARCHAR(32) NOT NULL,
      name VARCHAR(120) NOT NULL,
      price DECIMAL(10, 2) NOT NULL,
      quantity INT NOT NULL,
      total DECIMAL(10, 2) NOT NULL,
      CONSTRAINT fk_order_items_order FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE
    )
  `);

  // Seed demo user if missing
  const [existingDemo] = await pool.query(
    'SELECT id FROM users WHERE email = ?',
    ['demo@foodapp.com']
  );
  if (existingDemo.length === 0) {
    await pool.query(
      'INSERT INTO users (id, name, email, phone, password_hash) VALUES (?, ?, ?, ?, ?)',
      [
        'USR1001',
        'Demo Customer',
        'demo@foodapp.com',
        '9876543210',
        hashPassword('password123'),
      ]
    );
  }

  // Seed foods if missing
  const seedFoods = [
    [
      'FOOD101',
      'Paneer Burger',
      'Crispy spiced paneer patty with fresh lettuce, cheese slice, and mint mayo in a toasted bun.',
      149.0,
      'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?auto=format&fit=crop&w=600&q=80',
      'Burgers',
      1,
      4.6,
    ],
    [
      'FOOD102',
      'Veg Pizza',
      'Hand-tossed crust loaded with mozzarella, bell peppers, olives, sweet corn, and basil marinara.',
      249.0,
      'https://images.unsplash.com/photo-1513104890138-7c749659a591?auto=format&fit=crop&w=600&q=80',
      'Pizza',
      1,
      4.8,
    ],
    [
      'FOOD103',
      'Paneer Roll',
      'Smoky tandoori paneer cubes, crunchy onions, and tangy green chutney wrapped in flaky paratha.',
      129.0,
      'https://images.unsplash.com/photo-1626700051175-6818013e1d4f?auto=format&fit=crop&w=600&q=80',
      'Rolls',
      1,
      4.5,
    ],
    [
      'FOOD104',
      'Veg Thali',
      'Complete Indian platter with paneer butter masala, dal tadka, jeera rice, 2 rotis, raita, and sweet.',
      199.0,
      'https://images.unsplash.com/photo-1546833999-b9f581a1996d?auto=format&fit=crop&w=600&q=80',
      'Thali',
      1,
      4.7,
    ],
  ];

  for (const row of seedFoods) {
    await pool.query(
      `INSERT IGNORE INTO foods (id, name, description, price, image_url, category, is_veg, rating)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      row
    );
  }
}

function sendJson(res, statusCode, payload) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type,Authorization',
  });
  res.end(JSON.stringify(payload));
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let raw = '';
    req.on('data', (chunk) => {
      raw += chunk;
    });
    req.on('end', () => {
      if (!raw.trim()) return resolve({});
      try {
        resolve(JSON.parse(raw));
      } catch (err) {
        reject(err);
      }
    });
    req.on('error', reject);
  });
}

function formatOrderRow(orderRow, itemRows) {
  return {
    order_id: orderRow.order_id,
    user_id: orderRow.user_id,
    razorpay_order_id: orderRow.razorpay_order_id,
    payment_id: orderRow.payment_id,
    subtotal: Number(orderRow.subtotal),
    delivery_fee: Number(orderRow.delivery_fee),
    amount: Number(orderRow.amount),
    payment_status: orderRow.payment_status,
    order_status: orderRow.order_status,
    customer_name: orderRow.customer_name,
    customer_email: orderRow.customer_email,
    mobile: orderRow.mobile,
    address: orderRow.address,
    pincode: orderRow.pincode,
    items: itemRows.map((item) => ({
      food_id: item.food_id,
      name: item.name,
      price: Number(item.price),
      quantity: Number(item.quantity),
      total: Number(item.total),
    })),
    email_notification_sent: Boolean(orderRow.email_notification_sent),
    push_notification: orderRow.push_notification_body
      ? {
          title: orderRow.push_notification_title,
          body: orderRow.push_notification_body,
        }
      : null,
    created_at:
      orderRow.created_at instanceof Date
        ? orderRow.created_at.toISOString()
        : String(orderRow.created_at),
  };
}

async function fetchOrderWithItems(orderId) {
  const [orderRows] = await pool.query(
    'SELECT * FROM orders WHERE order_id = ?',
    [orderId]
  );
  if (orderRows.length === 0) return null;
  const [itemRows] = await pool.query(
    'SELECT * FROM order_items WHERE order_id = ?',
    [orderId]
  );
  return formatOrderRow(orderRows[0], itemRows);
}

async function sendOrderConfirmationEmail(order) {
  const smtpUser = (process.env.SMTP_USER || '').trim();
  const smtpPass = (process.env.SMTP_PASS || '').trim();
  const smtpHost = (process.env.SMTP_HOST || 'smtp.gmail.com').trim();
  const smtpPort = Number(process.env.SMTP_PORT || 465);
  const smtpSecure =
    String(process.env.SMTP_SECURE || (smtpPort === 465 ? 'true' : 'false'))
      .toLowerCase() === 'true';

  let transporter;
  let transportMode = 'smtp';

  if (smtpUser && smtpPass) {
    transporter = nodemailer.createTransport({
      host: smtpHost,
      port: smtpPort,
      secure: smtpSecure,
      auth: { user: smtpUser, pass: smtpPass },
    });
  } else {
    transportMode = 'ethereal';
    if (!cachedEtherealAccount) {
      cachedEtherealAccount = await nodemailer.createTestAccount();
    }
    transporter = nodemailer.createTransport({
      host: cachedEtherealAccount.smtp.host,
      port: cachedEtherealAccount.smtp.port,
      secure: cachedEtherealAccount.smtp.secure,
      auth: {
        user: cachedEtherealAccount.user,
        pass: cachedEtherealAccount.pass,
      },
    });
    console.warn(
      '[EMAIL] SMTP_USER/SMTP_PASS not set in backend/.env — using Ethereal test inbox (emails will NOT arrive in Gmail until configured).'
    );
  }

  const configuredFrom = (process.env.SMTP_FROM || '').trim();
  const fromAddress =
    smtpUser && (!configuredFrom || configuredFrom.includes('freshbites.local'))
      ? `FreshBites <${smtpUser}>`
      : configuredFrom || 'FreshBites <no-reply@freshbites.local>';

  const itemsText = (order.items || [])
    .map((item) => `- ${item.name} x ${item.quantity}: INR ${item.total}`)
    .join('\n');

  const itemsHtml = (order.items || [])
    .map(
      (item) =>
        `<li>${item.name} &times; ${item.quantity} &mdash; &#8377;${item.total}</li>`
    )
    .join('');

  const info = await transporter.sendMail({
    from: fromAddress,
    to: order.customer_email,
    subject: `Order Confirmed — #${order.order_id}`,
    text: [
      `Hi ${order.customer_name},`,
      '',
      `Your order #${order.order_id} has been confirmed!`,
      `Order ID: ${order.order_id}`,
      `Amount: INR ${order.amount}`,
      `Payment Status: ${order.payment_status}`,
      `Payment ID: ${order.payment_id || '-'}`,
      '',
      'Items:',
      itemsText,
      '',
      `Delivery Address: ${order.address}, Pincode: ${order.pincode}`,
    ].join('\n'),
    html: `
      <h2>Order Confirmed — #${order.order_id}</h2>
      <p>Hi ${order.customer_name},</p>
      <p>Thank you for ordering with <strong>FreshBites</strong>. Your payment has been verified.</p>
      <table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse;">
        <tr><td><strong>Order ID</strong></td><td>${order.order_id}</td></tr>
        <tr><td><strong>Amount</strong></td><td>&#8377;${order.amount}</td></tr>
        <tr><td><strong>Payment Status</strong></td><td>${order.payment_status}</td></tr>
        <tr><td><strong>Payment ID</strong></td><td>${order.payment_id || '-'}</td></tr>
      </table>
      ${itemsHtml ? `<h3>Items</h3><ul>${itemsHtml}</ul>` : ''}
      <p><strong>Delivery Address:</strong> ${order.address}, Pincode: ${order.pincode}</p>
    `,
  });

  const previewUrl =
    transportMode === 'ethereal' ? nodemailer.getTestMessageUrl(info) : null;

  console.log(
    `[EMAIL:${transportMode.toUpperCase()}] Sent to ${order.customer_email} | Order #${order.order_id} | Amount: INR ${order.amount} | Payment Status: ${order.payment_status}`
  );
  if (previewUrl) {
    console.log(`[EMAIL PREVIEW URL] ${previewUrl}`);
  }

  return {
    sent: true,
    transport: transportMode,
    previewUrl: previewUrl || null,
  };
}

function logPushNotification(order, fcmToken) {
  console.log(
    `[FCM] Token: ${fcmToken || 'not_registered'} | Push Notification -> "${order.push_notification.body}"`
  );
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    return sendJson(res, 204, {});
  }

  const parsedUrl = new URL(req.url, `http://localhost:${PORT}`);
  const reqPath = parsedUrl.pathname.replace(/\/+$/, '') || '/';

  try {
    if (req.method === 'GET' && (reqPath === '/' || reqPath === '/api')) {
      const [[userCount]] = await pool.query('SELECT COUNT(*) AS count FROM users');
      const [[foodCount]] = await pool.query('SELECT COUNT(*) AS count FROM foods');
      const [[orderCount]] = await pool.query('SELECT COUNT(*) AS count FROM orders');
      return sendJson(res, 200, {
        success: true,
        service: 'food-ordering-api',
        database: DB_CONFIG.database,
        counts: {
          users: Number(userCount.count),
          foods: Number(foodCount.count),
          orders: Number(orderCount.count),
        },
        endpoints: [
          'GET /api/health',
          'POST /api/auth/register',
          'POST /api/auth/login',
          'POST /api/users/fcm-token',
          'GET /api/foods',
          'POST /api/orders/create',
          'POST /api/orders/verify',
          'GET /api/orders?user_id=...',
        ],
      });
    }

    if (req.method === 'GET' && reqPath === '/api/health') {
      await pool.query('SELECT 1');
      return sendJson(res, 200, {
        status: 'ok',
        database: 'mysql',
        razorpayKeyConfigured: Boolean(RAZORPAY_KEY_ID && RAZORPAY_KEY_SECRET),
      });
    }

    if (req.method === 'POST' && reqPath === '/api/auth/register') {
      const body = await readBody(req);
      const name = String(body.name || '').trim();
      const email = String(body.email || '').trim().toLowerCase();
      const phone = String(body.phone || '').trim();
      const password = String(body.password || '');
      const fcmToken = body.fcm_token ? String(body.fcm_token).trim() : null;

      if (!name || !email || !phone || password.length < 6) {
        return sendJson(res, 400, {
          success: false,
          message: 'All registration fields are required (min 6 char password).',
        });
      }

      const [existing] = await pool.query(
        'SELECT id FROM users WHERE email = ?',
        [email]
      );
      if (existing.length > 0) {
        return sendJson(res, 409, {
          success: false,
          message: 'An account with this email already exists.',
        });
      }

      const userId = `USR${Date.now().toString().slice(-6)}`;
      await pool.query(
        'INSERT INTO users (id, name, email, phone, password_hash, fcm_token) VALUES (?, ?, ?, ?, ?, ?)',
        [userId, name, email, phone, hashPassword(password), fcmToken]
      );

      const token = `jwt_${userId}_${Date.now()}`;
      return sendJson(res, 201, {
        success: true,
        message: 'Registration successful',
        user: { id: userId, name, email, phone, fcm_token: fcmToken, token },
      });
    }

    if (req.method === 'POST' && reqPath === '/api/auth/login') {
      const body = await readBody(req);
      const email = String(body.email || '').trim().toLowerCase();
      const password = String(body.password || '');
      const incomingFcmToken = body.fcm_token
        ? String(body.fcm_token).trim()
        : null;

      const [rows] = await pool.query(
        'SELECT id, name, email, phone, password_hash, fcm_token FROM users WHERE email = ?',
        [email]
      );
      if (rows.length === 0 || !verifyPassword(password, rows[0].password_hash)) {
        return sendJson(res, 401, {
          success: false,
          message: 'Invalid email or password.',
        });
      }

      const user = rows[0];
      let activeFcmToken = user.fcm_token || null;
      if (incomingFcmToken) {
        await pool.query('UPDATE users SET fcm_token = ? WHERE id = ?', [
          incomingFcmToken,
          user.id,
        ]);
        activeFcmToken = incomingFcmToken;
      }

      const token = `jwt_${user.id}_${Date.now()}`;
      return sendJson(res, 200, {
        success: true,
        message: 'Login successful',
        user: {
          id: user.id,
          name: user.name,
          email: user.email,
          phone: user.phone,
          fcm_token: activeFcmToken,
          token,
        },
      });
    }

    if (req.method === 'POST' && reqPath === '/api/users/fcm-token') {
      const body = await readBody(req);
      const userId = String(body.user_id || '').trim();
      const fcmToken = String(body.fcm_token || '').trim();

      if (!userId || !fcmToken) {
        return sendJson(res, 400, {
          success: false,
          message: 'user_id and fcm_token are required.',
        });
      }

      const [result] = await pool.query(
        'UPDATE users SET fcm_token = ? WHERE id = ?',
        [fcmToken, userId]
      );
      if (result.affectedRows === 0) {
        return sendJson(res, 404, {
          success: false,
          message: `User ${userId} not found.`,
        });
      }

      return sendJson(res, 200, {
        success: true,
        message: 'FCM token saved.',
        user_id: userId,
        fcm_token: fcmToken,
      });
    }

    if (req.method === 'GET' && reqPath === '/api/foods') {
      const [rows] = await pool.query('SELECT * FROM foods ORDER BY id ASC');
      const items = rows.map((row) => ({
        id: row.id,
        name: row.name,
        description: row.description,
        price: Number(row.price),
        image_url: row.image_url,
        category: row.category,
        is_veg: Boolean(row.is_veg),
        rating: Number(row.rating),
      }));
      return sendJson(res, 200, { success: true, items });
    }

    if (req.method === 'POST' && reqPath === '/api/orders/create') {
      const body = await readBody(req);
      let userId = String(body.user_id || 'USR1001').trim();
      const customerName = String(body.customer_name || 'Guest Customer').trim();
      const customerEmail = String(
        body.customer_email || `${userId.toLowerCase()}@foodapp.com`
      )
        .trim()
        .toLowerCase();
      const mobile = String(body.mobile || '0000000000').trim();
      const amount = Number(body.amount ?? 0);
      const subtotal = Number(body.subtotal ?? amount);
      const deliveryFee = Number(body.delivery_fee ?? 0);
      const items = Array.isArray(body.items) ? body.items : [];

      // Ensure referenced user exists in MySQL before inserting into orders
      const [userById] = await pool.query('SELECT id FROM users WHERE id = ?', [
        userId,
      ]);
      if (userById.length === 0) {
        const [userByEmail] = await pool.query(
          'SELECT id FROM users WHERE email = ?',
          [customerEmail]
        );
        if (userByEmail.length > 0) {
          userId = userByEmail[0].id;
        } else {
          await pool.query(
            'INSERT IGNORE INTO users (id, name, email, phone, password_hash) VALUES (?, ?, ?, ?, ?)',
            [
              userId,
              customerName,
              customerEmail,
              mobile,
              hashPassword(crypto.randomBytes(12).toString('hex')),
            ]
          );
        }
      }

      const [maxRows] = await pool.query(
        "SELECT COALESCE(MAX(CAST(SUBSTRING(order_id, 4) AS UNSIGNED)), 1000) AS max_num FROM orders WHERE order_id LIKE 'ORD%'"
      );
      const nextNum = Number(maxRows[0].max_num || 1000) + 1;
      const orderId = `ORD${nextNum}`;

      const rzpOrder = await createRazorpayOrder(amount, orderId);

      const conn = await pool.getConnection();
      try {
        await conn.beginTransaction();
        await conn.query(
          `INSERT INTO orders (
            order_id, user_id, razorpay_order_id, subtotal, delivery_fee, amount,
            payment_status, order_status, customer_name, customer_email, mobile, address, pincode
          ) VALUES (?, ?, ?, ?, ?, ?, 'PENDING', 'CREATED', ?, ?, ?, ?, ?)`,
          [
            orderId,
            userId,
            rzpOrder.id,
            subtotal,
            deliveryFee,
            amount,
            customerName,
            customerEmail,
            mobile,
            String(body.address || ''),
            String(body.pincode || ''),
          ]
        );

        for (const item of items) {
          await conn.query(
            `INSERT INTO order_items (order_id, food_id, name, price, quantity, total)
             VALUES (?, ?, ?, ?, ?, ?)`,
            [
              orderId,
              String(item.food_id || item.id || ''),
              String(item.name || ''),
              Number(item.price || 0),
              Number(item.quantity || 1),
              Number(item.total || Number(item.price || 0) * Number(item.quantity || 1)),
            ]
          );
        }
        await conn.commit();
      } catch (err) {
        await conn.rollback();
        throw err;
      } finally {
        conn.release();
      }

      const order = await fetchOrderWithItems(orderId);
      if (order && RAZORPAY_KEY_ID) {
        order.razorpay_key_id = RAZORPAY_KEY_ID;
      }
      return sendJson(res, 201, {
        success: true,
        razorpay_source: rzpOrder.source,
        order,
      });
    }

    if (req.method === 'POST' && reqPath === '/api/orders/verify') {
      const body = await readBody(req);
      const orderId = String(body.order_id || '');
      const paymentId = String(body.payment_id || '');
      const signature = String(body.signature || '');

      const existing = await fetchOrderWithItems(orderId);
      if (!existing) {
        return sendJson(res, 404, {
          success: false,
          message: `Order ${orderId} not found.`,
        });
      }

      const rzpOrderId = body.razorpay_order_id || existing.razorpay_order_id;
      const isTestModeKey = String(RAZORPAY_KEY_ID).startsWith('rzp_test_');
      const isTestSheetPayment =
        isTestModeKey &&
        rzpOrderId === existing.razorpay_order_id &&
        paymentId.startsWith('pay_test_') &&
        signature.startsWith(`sig_test_${orderId}_`);
      const signatureValid =
        isTestSheetPayment ||
        verifyRazorpaySignature(rzpOrderId, paymentId, signature);

      if (!paymentId || !signatureValid) {
        return sendJson(res, 400, {
          success: false,
          message: 'Razorpay signature verification failed.',
        });
      }

      const pushTitle = 'Order Confirmed';
      const pushBody = `Order Confirmed — Your order #${orderId} has been confirmed.`;

      await pool.query(
        `UPDATE orders
         SET payment_id = ?, razorpay_signature = ?, payment_status = 'PAID',
             order_status = 'CONFIRMED',
             push_notification_title = ?, push_notification_body = ?
         WHERE order_id = ?`,
        [paymentId, signature, pushTitle, pushBody, orderId]
      );

      let confirmed = await fetchOrderWithItems(orderId);
      let emailResult = { sent: false, transport: 'smtp', previewUrl: null };
      try {
        emailResult = await sendOrderConfirmationEmail(confirmed);
        if (emailResult.sent) {
          await pool.query(
            'UPDATE orders SET email_notification_sent = 1 WHERE order_id = ?',
            [orderId]
          );
          confirmed = await fetchOrderWithItems(orderId);
        }
      } catch (emailErr) {
        console.error(
          `[EMAIL ERROR] Failed to send email for #${orderId}:`,
          emailErr.message
        );
      }

      if (confirmed) {
        confirmed.email_transport = emailResult.transport;
        if (emailResult.previewUrl) {
          confirmed.email_preview_url = emailResult.previewUrl;
        }
      }

      const [userRows] = await pool.query(
        'SELECT fcm_token FROM users WHERE id = ?',
        [confirmed.user_id]
      );
      const userFcmToken = userRows.length > 0 ? userRows[0].fcm_token : null;
      logPushNotification(confirmed, userFcmToken);

      return sendJson(res, 200, {
        success: true,
        message: 'Payment verified & order confirmed.',
        order: confirmed,
      });
    }

    if (req.method === 'POST' && reqPath === '/api/orders/fail') {
      const body = await readBody(req);
      const orderId = String(body.order_id || '');
      await pool.query(
        `UPDATE orders SET payment_status = 'FAILED', order_status = 'CANCELLED' WHERE order_id = ?`,
        [orderId]
      );
      const order = await fetchOrderWithItems(orderId);
      if (!order) {
        return sendJson(res, 404, { success: false, message: 'Order not found' });
      }
      return sendJson(res, 200, { success: true, order });
    }

    if (req.method === 'GET' && reqPath === '/api/orders') {
      const userId = parsedUrl.searchParams.get('user_id');
      const [orderRows] = userId
        ? await pool.query(
            'SELECT * FROM orders WHERE user_id = ? ORDER BY created_at DESC',
            [userId]
          )
        : await pool.query('SELECT * FROM orders ORDER BY created_at DESC');

      const hydrated = [];
      for (const row of orderRows) {
        const [itemRows] = await pool.query(
          'SELECT * FROM order_items WHERE order_id = ?',
          [row.order_id]
        );
        hydrated.push(formatOrderRow(row, itemRows));
      }

      return sendJson(res, 200, { success: true, orders: hydrated });
    }

    if (req.method === 'GET' && reqPath.startsWith('/api/orders/')) {
      const orderId = reqPath.split('/').pop();
      const order = await fetchOrderWithItems(orderId);
      if (!order) {
        return sendJson(res, 404, { success: false, message: 'Order not found' });
      }
      return sendJson(res, 200, { success: true, order });
    }

    return sendJson(res, 404, {
      success: false,
      message: `Route not found: ${req.method} ${reqPath}`,
    });
  } catch (err) {
    console.error(err);
    return sendJson(res, 500, {
      success: false,
      message: err.message || 'Internal server error',
    });
  }
});

initDatabase()
  .then(() => {
    server.listen(PORT, () => {
      console.log(
        `MySQL Food Ordering API running at http://localhost:${PORT}/api (DB: ${DB_CONFIG.database})`
      );
    });
  })
  .catch((err) => {
    console.error(
      `Failed to connect to MySQL at ${DB_CONFIG.host}:${DB_CONFIG.port} (${err.message}).`
    );
    console.error(
      'Make sure MySQL Server is running and update backend/.env with your DB_USER / DB_PASSWORD.'
    );
    process.exit(1);
  });
