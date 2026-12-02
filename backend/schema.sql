CREATE DATABASE IF NOT EXISTS food_ordering_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE food_ordering_db;

CREATE TABLE IF NOT EXISTS users (
  id VARCHAR(32) PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  email VARCHAR(191) NOT NULL UNIQUE,
  phone VARCHAR(20) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  fcm_token VARCHAR(255) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS foods (
  id VARCHAR(32) PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  description TEXT NOT NULL,
  price DECIMAL(10, 2) NOT NULL,
  image_url VARCHAR(500) NOT NULL,
  category VARCHAR(60) NOT NULL,
  is_veg TINYINT(1) NOT NULL DEFAULT 1,
  rating DECIMAL(3, 1) NOT NULL DEFAULT 4.5
);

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
  CONSTRAINT fk_orders_user FOREIGN KEY (user_id) REFERENCES users(id)
    ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS order_items (
  id INT AUTO_INCREMENT PRIMARY KEY,
  order_id VARCHAR(32) NOT NULL,
  food_id VARCHAR(32) NOT NULL,
  name VARCHAR(120) NOT NULL,
  price DECIMAL(10, 2) NOT NULL,
  quantity INT NOT NULL,
  total DECIMAL(10, 2) NOT NULL,
  CONSTRAINT fk_order_items_order FOREIGN KEY (order_id) REFERENCES orders(order_id)
    ON DELETE CASCADE
);

INSERT IGNORE INTO foods (id, name, description, price, image_url, category, is_veg, rating) VALUES
('FOOD101', 'Paneer Burger', 'Crispy spiced paneer patty with fresh lettuce, cheese slice, and mint mayo in a toasted bun.', 149.00, 'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?auto=format&fit=crop&w=600&q=80', 'Burgers', 1, 4.6),
('FOOD102', 'Veg Pizza', 'Hand-tossed crust loaded with mozzarella, bell peppers, olives, sweet corn, and basil marinara.', 249.00, 'https://images.unsplash.com/photo-1513104890138-7c749659a591?auto=format&fit=crop&w=600&q=80', 'Pizza', 1, 4.8),
('FOOD103', 'Paneer Roll', 'Smoky tandoori paneer cubes, crunchy onions, and tangy green chutney wrapped in flaky paratha.', 129.00, 'https://images.unsplash.com/photo-1626700051175-6818013e1d4f?auto=format&fit=crop&w=600&q=80', 'Rolls', 1, 4.5),
('FOOD104', 'Veg Thali', 'Complete Indian platter with paneer butter masala, dal tadka, jeera rice, 2 rotis, raita, and sweet.', 199.00, 'https://images.unsplash.com/photo-1546833999-b9f581a1996d?auto=format&fit=crop&w=600&q=80', 'Thali', 1, 4.7);

