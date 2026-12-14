-- I. Tạo bảng --
-- Bảng: Thông tin khách hàng (Customers)
CREATE TABLE customers (
    customer_id VARCHAR(20) PRIMARY KEY,       -- Mã số định danh khách hàng duy nhất (CIF)
    full_name VARCHAR(100) NOT NULL,           -- Họ và tên
    citizen_id VARCHAR(12) UNIQUE NOT NULL,    -- Số CCCD gắn chip
    phone_number VARCHAR(15) UNIQUE NOT NULL   -- Số điện thoại đăng ký
);

-- Bảng: Thông tin tài khoản ngân hàng (Accounts)
CREATE TABLE accounts (
    account_no VARCHAR(20) PRIMARY KEY,              -- Số tài khoản (Khóa chính)
    customer_id VARCHAR(20) NOT NULL,                -- Liên kết sang bảng customers
    bank_code VARCHAR(20) NOT NULL,                  -- Mã ngân hàng (VD: VCB, TCB, MB)
    balance NUMERIC(15, 2) NOT NULL DEFAULT 0.00,    -- Số dư khả dụng (dùng NUMERIC chuẩn tiền tệ)
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',    -- Trạng thái: ACTIVE, LOCKED
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,   -- Thời điểm cập nhật số dư gần nhất
    CONSTRAINT fk_customer_id FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

-- Bảng: Lịch sử giao dịch chuyển tiền 24/7 (Transactions)
CREATE TABLE transactions (
    trans_id VARCHAR(30) PRIMARY KEY,                -- Mã giao dịch nội bộ (VD: TXN_001)
    ref_no VARCHAR(50) NOT NULL,                     -- Mã tham chiếu cổng NAPAS 24/7
    from_acc VARCHAR(20) NOT NULL,                   -- Số tài khoản nguồn
    to_acc VARCHAR(20) NOT NULL,                     -- Số tài khoản đích
    to_bank VARCHAR(20) NOT NULL,                    -- Mã ngân hàng nhận
    amount NUMERIC(15, 2) NOT NULL,                  -- Số tiền chuyển khoản
    content VARCHAR(160),                            -- Nội dung chuyển khoản
    status VARCHAR(20) NOT NULL,                     -- Trạng thái: SUCCESS, FAILED, PENDING
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,  -- Thời điểm tạo giao dịch
    CONSTRAINT fk_from_acc FOREIGN KEY (from_acc) REFERENCES accounts(account_no)
);

-- Bảng: Nhật ký biến động số dư phục vụ đối chiếu (Balance Histories)
CREATE TABLE balance_histories (
    log_id BIGSERIAL PRIMARY KEY,                     -- Dùng BIGSERIAL vì log biến động tăng rất nhanh
    trans_id VARCHAR(30) NOT NULL,                    -- Mã giao dịch (VD: TXN_001)
    account_no VARCHAR(20) NOT NULL,                  -- Số tài khoản
    bank_code VARCHAR(20) NOT NULL,                   -- Mã ngân hàng (VD: TCB, VCB, BIDV)
    change_type VARCHAR(10) NOT NULL CHECK (change_type IN ('DEBIT', 'CREDIT')), -- DEBIT: trừ tiền; CREDIT: cộng tiền
    amount NUMERIC(15, 2) NOT NULL CHECK (amount > 0), -- Số tiền biến động phải luôn dương
    balance_before NUMERIC(15, 2) NOT NULL,           -- Số dư trước giao dịch
    balance_after NUMERIC(15, 2) NOT NULL,            -- Số dư sau giao dịch
    logged_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_trans_id FOREIGN KEY (trans_id) REFERENCES transactions(trans_id),
    CONSTRAINT fk_account_no FOREIGN KEY (account_no) REFERENCES accounts(account_no)
);



-- II. Dữ liệu mẫu --
-- Bảng customers (3 khách hàng tương ứng với 4 tài khoản)
INSERT INTO customers (customer_id, full_name, citizen_id, phone_number) VALUES
('CIF_001', 'DO THI THANH HUYEN', '001199001234', '0912345678'),  -- Sở hữu 2 tài khoản TCB bên dưới
('CIF_002', 'NGUYEN VAN AN', '001095005678', '0987654321'),       -- Chủ tài khoản nhận VCB
('CIF_003', 'LE HOANG NAM', '001092009999', '0901122334');  

-- Bảng accounts (Liên kết qua khóa ngoại customer_id)
INSERT INTO accounts (account_no, customer_id, bank_code, balance, status) VALUES
('19035678901234', 'CIF_001', 'TCB', 20000000.00, 'ACTIVE'),      -- TK TCB hợp lệ của Huyền (Gốc 20tr)
('19039998887776', 'CIF_001', 'TCB', 1000000000.00, 'ACTIVE'),    -- TK VIP TCB hợp lệ của Huyền (Gốc 1 tỷ)
('9876543210', 'CIF_002', 'VCB', 5000000.00, 'ACTIVE'),           -- TK VCB hợp lệ VCB của An (Gốc 5tr)
('1122334455', 'CIF_003', 'BIDV', 1000000.00, 'LOCKED');          -- TK BIDV không hợp lệ của An (Gốc 1tr)

-- Bảng transactions (3 giao dịch đại diện: Happy Case, Biên 500tr, và Giao dịch lỗi)

-- Bảng balance_audit_logs (Khớp với giao dịch thành công ở bảng transactions)



-- III. Giao dịch chuyển tiền từ --
-- 3.1. Lệnh thực hiện giao dịch chuyển tiền từ TCB (Gốc 20tr -> còn 19.5tr)---
BEGIN;

-- 3.1.1. Tạo bản ghi giao dịch tổng ở bảng transactions trước
INSERT INTO transactions (trans_id, ref_no, from_acc, to_acc, to_bank, amount, content, status) 
VALUES
('TXN_001', 'NAPAS_TCB_001', '19035678901234', '9876543210', 'VCB', 500000.00, 'Do Thi Thanh Huyen chuyen khoan 500k', 'SUCCESS');

-- 3.1.2. Trừ 500k ở tài khoản nguồn TCB (20tr -> 19.5tr)
UPDATE accounts 
SET balance = balance - 500000.00, 
	updated_at = CURRENT_TIMESTAMP
WHERE account_no = '19035678901234' AND bank_code = 'TCB';

-- 3.1.3. Cộng 500k vào tài khoản nhận VCB (5tr -> 5.5tr)
UPDATE accounts 
SET balance = balance + 500000.00,
	updated_at = CURRENT_TIMESTAMP
WHERE account_no = '9876543210' AND bank_code = 'VCB';

-- 3.1.4. Ghi lích sử biến động số dư
INSERT INTO balance_histories (account_no, bank_code, trans_id, change_type, amount, balance_before, balance_after) 
VALUES 
('19035678901234', 'TCB', 'TXN_001', 'DEBIT', 500000.00, 20000000.00, 19500000.00),
('9876543210', 'VCB', 'TXN_001', 'CREDIT', 500000.00, 5000000.00, 5500000.00);

COMMIT;


-- 3.2. Lệnh chuyển khoản từ VIP TCB (Gốc 1 tỷ -> còn 500tr) --
BEGIN;

-- 3.2.1. Tạo bản ghi giao dịch ở bảng transactions trước
INSERT INTO transactions (trans_id, ref_no, from_acc, to_acc, to_bank, amount, content, status) 
VALUES
('TXN_002', 'NAPAS_TCB_002', '19039998887776', '9876543210', 'VCB', 500000000.00, 'Do Thi Thanh Huyen chuyen khoan 500tr', 'SUCCESS');

-- 3.2.2. Trừ 500tr ở tài khoản nguồn TCB (1 tỷ -> 500tr)
UPDATE accounts a 
SET balance = a.balance - 500000000.00,
	updated_at = CURRENT_TIMESTAMP
WHERE a.account_no = '19039998887776' AND a.bank_code = 'TCB';

-- 3.2.3. Cộng 500tr vào tài khoản nhận VCB (5.5tr -> 505.5tr)
UPDATE accounts a 
SET balance = a.balance + 500000000.00,
	updated_at = CURRENT_TIMESTAMP
WHERE a.account_no = '9876543210' AND a.bank_code = 'VCB';

-- 3.2.4. Ghi lịch sử biến động số dư
INSERT INTO balance_histories (account_no, bank_code, trans_id, change_type, amount, balance_before, balance_after) 
VALUES
('19039998887776', 'TCB', 'TXN_002', 'DEBIT', 500000000.00, 1000000000.00, 500000000.00),
('9876543210', 'VCB', 'TXN_002', 'CREDIT', 500000000.00, 5500000.00, 505500000.00);

COMMIT;


-- 3.3. Lệnh chuyển tiền sang TK BIDV bị khóa (Giao dịch FAILED - Không đổi số dư) ---
BEGIN;

-- 3.3.1. Tạo bản ghi giao dịch thất bại ở bảng transactions
INSERT INTO transactions (trans_id, ref_no, from_acc, to_acc, to_bank, amount, content, status) 
VALUES
('TXN_003', 'NAPAS_TCB_003', '19035678901234', '1122334455', 'BIDV', 200000.00, 'Do Thi Thanh Huyen chuyen khoan 200k', 'FAILED');

-- (Không UPDATE bảng accounts và không INSERT bảng balance_histories vì giao dịch FAILED)

COMMIT;



-- IV. Kiểm tra số dư --
-- 4.1. Tìm tất cả tài khoản của người dùng 'DO THI THANH HUYEN' (qua CCCD)
SELECT c.citizen_id, c.full_name, a.bank_code, a.account_no, a.balance, a.status  
FROM customers c 
JOIN accounts a ON c.customer_id = a.customer_id 
WHERE c.citizen_id = '001199001234'

-- 4.2. Lịch sử giao dịch của người dùng 'DO THI THANH HUYEN' có STK:19035678901234 & 19039998887776
SELECT *
FROM transactions t
WHERE t.from_acc IN ('19035678901234', '19039998887776')
ORDER BY t.created_at DESC;

-- 4.3. Kiểm tra các giao dịch FAILED
SELECT *
FROM transactions t 
WHERE t.status = 'FAILED';

-- 4.4. Đối chiếu số dư trước và sau khi phát sinh giao dịch chuyển đi 'TXN_001' (Số dư trước - Số tiền chuyển = Số dư sau)
SELECT t.trans_id, bh.bank_code, bh.account_no, b-- I. Tạo bảng --
-- Bảng: Thông tin khách hàng (Customers)
CREATE TABLE customers (
    customer_id VARCHAR(20) PRIMARY KEY,       -- Mã số định danh khách hàng duy nhất (CIF)
    full_name VARCHAR(100) NOT NULL,           -- Họ và tên
    citizen_id VARCHAR(12) UNIQUE NOT NULL,    -- Số CCCD gắn chip
    phone_number VARCHAR(15) UNIQUE NOT NULL   -- Số điện thoại đăng ký
);

-- Bảng: Thông tin tài khoản ngân hàng (Accounts)
CREATE TABLE accounts (
    account_no VARCHAR(20) PRIMARY KEY,              -- Số tài khoản (Khóa chính)
    customer_id VARCHAR(20) NOT NULL,                -- Liên kết sang bảng customers
    bank_code VARCHAR(20) NOT NULL,                  -- Mã ngân hàng (VD: VCB, TCB, MB)
    balance NUMERIC(15, 2) NOT NULL DEFAULT 0.00,    -- Số dư khả dụng (dùng NUMERIC chuẩn tiền tệ)
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',    -- Trạng thái: ACTIVE, LOCKED
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,   -- Thời điểm cập nhật số dư gần nhất
    CONSTRAINT fk_customer_id FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

-- Bảng: Lịch sử giao dịch chuyển tiền 24/7 (Transactions)
CREATE TABLE transactions (
    trans_id VARCHAR(30) PRIMARY KEY,                -- Mã giao dịch nội bộ (VD: TXN_001)
    ref_no VARCHAR(50) NOT NULL,                     -- Mã tham chiếu cổng NAPAS 24/7
    from_acc VARCHAR(20) NOT NULL,                   -- Số tài khoản nguồn
    to_acc VARCHAR(20) NOT NULL,                     -- Số tài khoản đích
    to_bank VARCHAR(20) NOT NULL,                    -- Mã ngân hàng nhận
    amount NUMERIC(15, 2) NOT NULL,                  -- Số tiền chuyển khoản
    content VARCHAR(160),                            -- Nội dung chuyển khoản
    status VARCHAR(20) NOT NULL,                     -- Trạng thái: SUCCESS, FAILED, PENDING
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,  -- Thời điểm tạo giao dịch
    CONSTRAINT fk_from_acc FOREIGN KEY (from_acc) REFERENCES accounts(account_no)
);

-- Bảng: Nhật ký biến động số dư phục vụ đối chiếu (Balance Histories)
CREATE TABLE balance_histories (
    log_id BIGSERIAL PRIMARY KEY,                     -- Dùng BIGSERIAL vì log biến động tăng rất nhanh
    trans_id VARCHAR(30) NOT NULL,                    -- Mã giao dịch (VD: TXN_001)
    account_no VARCHAR(20) NOT NULL,                  -- Số tài khoản
    bank_code VARCHAR(20) NOT NULL,                   -- Mã ngân hàng (VD: TCB, VCB, BIDV)
    change_type VARCHAR(10) NOT NULL CHECK (change_type IN ('DEBIT', 'CREDIT')), -- DEBIT: trừ tiền; CREDIT: cộng tiền
    amount NUMERIC(15, 2) NOT NULL CHECK (amount > 0), -- Số tiền biến động phải luôn dương
    balance_before NUMERIC(15, 2) NOT NULL,           -- Số dư trước giao dịch
    balance_after NUMERIC(15, 2) NOT NULL,            -- Số dư sau giao dịch
    logged_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_trans_id FOREIGN KEY (trans_id) REFERENCES transactions(trans_id),
    CONSTRAINT fk_account_no FOREIGN KEY (account_no) REFERENCES accounts(account_no)
);



-- II. Dữ liệu mẫu --
-- Bảng customers (3 khách hàng tương ứng với 4 tài khoản)
INSERT INTO customers (customer_id, full_name, citizen_id, phone_number) VALUES
('CIF_001', 'DO THI THANH HUYEN', '001199001234', '0912345678'),  -- Sở hữu 2 tài khoản TCB bên dưới
('CIF_002', 'NGUYEN VAN AN', '001095005678', '0987654321'),       -- Chủ tài khoản nhận VCB
('CIF_003', 'LE HOANG NAM', '001092009999', '0901122334');  

-- Bảng accounts (Liên kết qua khóa ngoại customer_id)
INSERT INTO accounts (account_no, customer_id, bank_code, balance, status) VALUES
('19035678901234', 'CIF_001', 'TCB', 20000000.00, 'ACTIVE'),      -- TK TCB hợp lệ của Huyền (Gốc 20tr)
('19039998887776', 'CIF_001', 'TCB', 1000000000.00, 'ACTIVE'),    -- TK VIP TCB hợp lệ của Huyền (Gốc 1 tỷ)
('9876543210', 'CIF_002', 'VCB', 5000000.00, 'ACTIVE'),           -- TK VCB hợp lệ VCB của An (Gốc 5tr)
('1122334455', 'CIF_003', 'BIDV', 1000000.00, 'LOCKED');          -- TK BIDV không hợp lệ của An (Gốc 1tr)

-- Bảng transactions (3 giao dịch đại diện: Happy Case, Biên 500tr, và Giao dịch lỗi)

-- Bảng balance_audit_logs (Khớp với giao dịch thành công ở bảng transactions)



-- III. Giao dịch chuyển tiền từ --
-- 3.1. Lệnh thực hiện giao dịch chuyển tiền từ TCB (Gốc 20tr -> còn 19.5tr)---
BEGIN;

-- 3.1.1. Tạo bản ghi giao dịch tổng ở bảng transactions trước
INSERT INTO transactions (trans_id, ref_no, from_acc, to_acc, to_bank, amount, content, status) 
VALUES
('TXN_001', 'NAPAS_TCB_001', '19035678901234', '9876543210', 'VCB', 500000.00, 'Do Thi Thanh Huyen chuyen khoan 500k', 'SUCCESS');

-- 3.1.2. Trừ 500k ở tài khoản nguồn TCB (20tr -> 19.5tr)
UPDATE accounts 
SET balance = balance - 500000.00, 
	updated_at = CURRENT_TIMESTAMP
WHERE account_no = '19035678901234' AND bank_code = 'TCB';

-- 3.1.3. Cộng 500k vào tài khoản nhận VCB (5tr -> 5.5tr)
UPDATE accounts 
SET balance = balance + 500000.00,
	updated_at = CURRENT_TIMESTAMP
WHERE account_no = '9876543210' AND bank_code = 'VCB';

-- 3.1.4. Ghi lích sử biến động số dư
INSERT INTO balance_histories (account_no, bank_code, trans_id, change_type, amount, balance_before, balance_after) 
VALUES 
('19035678901234', 'TCB', 'TXN_001', 'DEBIT', 500000.00, 20000000.00, 19500000.00),
('9876543210', 'VCB', 'TXN_001', 'CREDIT', 500000.00, 5000000.00, 5500000.00);

COMMIT;


-- 3.2. Lệnh chuyển khoản từ VIP TCB (Gốc 1 tỷ -> còn 500tr) --
BEGIN;

-- 3.2.1. Tạo bản ghi giao dịch ở bảng transactions trước
INSERT INTO transactions (trans_id, ref_no, from_acc, to_acc, to_bank, amount, content, status) 
VALUES
('TXN_002', 'NAPAS_TCB_002', '19039998887776', '9876543210', 'VCB', 500000000.00, 'Do Thi Thanh Huyen chuyen khoan 500tr', 'SUCCESS');

-- 3.2.2. Trừ 500tr ở tài khoản nguồn TCB (1 tỷ -> 500tr)
UPDATE accounts a 
SET balance = a.balance - 500000000.00,
	updated_at = CURRENT_TIMESTAMP
WHERE a.account_no = '19039998887776' AND a.bank_code = 'TCB';

-- 3.2.3. Cộng 500tr vào tài khoản nhận VCB (5.5tr -> 505.5tr)
UPDATE accounts a 
SET balance = a.balance + 500000000.00,
	updated_at = CURRENT_TIMESTAMP
WHERE a.account_no = '9876543210' AND a.bank_code = 'VCB';

-- 3.2.4. Ghi lịch sử biến động số dư
INSERT INTO balance_histories (account_no, bank_code, trans_id, change_type, amount, balance_before, balance_after) 
VALUES
('19039998887776', 'TCB', 'TXN_002', 'DEBIT', 500000000.00, 1000000000.00, 500000000.00),
('9876543210', 'VCB', 'TXN_002', 'CREDIT', 500000000.00, 5500000.00, 505500000.00);

COMMIT;


-- 3.3. Lệnh chuyển tiền sang TK BIDV bị khóa (Giao dịch FAILED - Không đổi số dư) ---
BEGIN;

-- 3.3.1. Tạo bản ghi giao dịch thất bại ở bảng transactions
INSERT INTO transactions (trans_id, ref_no, from_acc, to_acc, to_bank, amount, content, status) 
VALUES
('TXN_003', 'NAPAS_TCB_003', '19035678901234', '1122334455', 'BIDV', 200000.00, 'Do Thi Thanh Huyen chuyen khoan 200k', 'FAILED');

-- (Không UPDATE bảng accounts và không INSERT bảng balance_histories vì giao dịch FAILED)

COMMIT;



-- IV. Kiểm tra số dư --
-- 4.1. Tìm tất cả tài khoản của người dùng 'DO THI THANH HUYEN' (qua CCCD)
SELECT c.citizen_id, c.full_name, a.bank_code, a.account_no, a.balance, a.status  
FROM customers c 
JOIN accounts a ON c.customer_id = a.customer_id 
WHERE c.citizen_id = '001199001234'

-- 4.2. Lịch sử giao dịch của người dùng 'DO THI THANH HUYEN' có STK:19035678901234 & 19039998887776
SELECT *
FROM transactions t
WHERE t.from_acc IN ('19035678901234', '19039998887776')
ORDER BY t.created_at DESC;

-- 4.3. Kiểm tra các giao dịch FAILED
SELECT *
FROM transactions t 
WHERE t.status = 'FAILED';

-- 4.4. Đối chiếu số dư trước và sau khi phát sinh giao dịch chuyển đi 'TXN_001' (Số dư trước - Số tiền chuyển = Số dư sau)
SELECT t.trans_id, bh.bank_code, bh.account_no, bh.change_type, bh.balance_before, bh.amount, bh.balance_after, (bh.balance_before - bh.amount) AS expected_after
FROM transactions t 
JOIN balance_histories bh ON t.trans_id = bh.trans_id 
WHERE t.trans_id = 'TXN_001' AND bh.change_type = 'DEBIT';


-- 4.5. Bắt lỗi nghiệp vụ: Giao dịch thất bại (FAILED) nhưng tài khoản người gửi vẫn bị trừ tiền.
SELECT t.trans_id , t.from_acc, t.amount, t.status
FROM transactions t 
WHERE t.status = 'FAILED' 
	AND t.trans_id IN (SELECT bh.trans_id FROM balance_histories bh WHERE bh.change_type = 'DEBIT')

