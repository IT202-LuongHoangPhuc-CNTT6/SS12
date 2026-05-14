-- Tạo và sử dụng Cơ sở dữ liệu
CREATE DATABASE IF NOT EXISTS social_network;
USE social_network;

-- 3.1 Bảng Users (Người dùng)
CREATE TABLE users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    username VARCHAR(50) NOT NULL UNIQUE,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- 3.2 Bảng Posts (Bài viết)
CREATE TABLE posts (
    post_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

-- 3.3 Bảng Comments (Bình luận)
CREATE TABLE comments (
    comment_id INT AUTO_INCREMENT PRIMARY KEY,
    post_id INT NOT NULL,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (post_id) REFERENCES posts(post_id) ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

-- 3.4 Bảng Friends (Mối quan hệ bạn bè)
CREATE TABLE friends (
    user_id INT,
    friend_id INT,
    status VARCHAR(20) CHECK (status IN ('pending', 'accepted')),
    PRIMARY KEY (user_id, friend_id),
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    FOREIGN KEY (friend_id) REFERENCES users(user_id) ON DELETE CASCADE,
    CHECK (user_id != friend_id) -- Chặn tự kết bạn
);

-- 3.5 Bảng Likes (Lượt thích)
CREATE TABLE likes (
    user_id INT,
    post_id INT,
    PRIMARY KEY (user_id, post_id),
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    FOREIGN KEY (post_id) REFERENCES posts(post_id) ON DELETE CASCADE
);

-- 2. Tối ưu hóa Hiệu năng (Performance Indexing)
-- Tạo chỉ mục cho cột thời gian đăng bài
CREATE INDEX idx_post_created_at ON posts(created_at);

-- 3. Truy vấn & Phân quyền (Views)
-- REQ-01: Hiển thị hồ sơ người dùng an toàn (Loại bỏ cột password)
CREATE VIEW vw_UserInfo AS
SELECT user_id, username, email, created_at
FROM users;

-- REQ-02: Báo cáo tương tác bài viết (Bao gồm cả bài viết có 0 tương tác)
CREATE VIEW vw_PostStatistics AS
SELECT 
    p.post_id,
    p.content,
    u.username,
    COUNT(DISTINCT l.user_id) AS total_likes,
    COUNT(DISTINCT c.comment_id) AS total_comments
FROM posts p
JOIN users u ON p.user_id = u.user_id
LEFT JOIN likes l ON p.post_id = l.post_id
LEFT JOIN comments c ON p.post_id = c.post_id
GROUP BY p.post_id, p.content, u.username;

-- 4. Xử lý Nghiệp vụ (Stored Procedures)
DELIMITER //

-- REQ-03: Đăng ký người dùng mới (Có kiểm tra trùng lặp Email)
CREATE PROCEDURE sp_RegisterUser(
    IN p_username VARCHAR(50),
    IN p_password VARCHAR(255),
    IN p_email VARCHAR(100)
)
BEGIN
    DECLARE v_email_exists INT DEFAULT 0;
    
    -- Kiểm tra sự tồn tại của Email
    SELECT COUNT(*) INTO v_email_exists 
    FROM users 
    WHERE email = p_email;
    
    IF v_email_exists > 0 THEN
        -- Chặn giao dịch và báo lỗi nếu Email đã tồn tại
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'Email đã được sử dụng';
    ELSE
        -- Thêm mới người dùng
        INSERT INTO users (username, password, email) 
        VALUES (p_username, p_password, p_email);
    END IF;
END //

-- REQ-04: Đăng bài viết mới (Trả về Mã bài viết)
CREATE PROCEDURE sp_CreatePost(
    IN p_user_id INT,
    IN p_content TEXT,
    OUT p_post_id INT
)
BEGIN
    INSERT INTO posts (user_id, content) 
    VALUES (p_user_id, p_content);
    
    -- Lấy ID của bài viết vừa được cấp tự động
    SET p_post_id = LAST_INSERT_ID();
END //

-- REQ-05: Lấy danh sách bạn bè phân trang (Trạng thái 'accepted')
CREATE PROCEDURE sp_GetFriends_Pagination(
    IN p_user_id INT,
    IN p_limit INT,
    IN p_offset INT
)
BEGIN
    -- Sử dụng UNION để lấy danh sách bạn bè 2 chiều 
    -- (Người dùng có thể là người gửi 'user_id' hoặc người nhận 'friend_id')
    SELECT u.username, u.email
    FROM friends f
    JOIN users u ON f.friend_id = u.user_id
    WHERE f.user_id = p_user_id AND f.status = 'accepted'
    
    UNION
    
    SELECT u.username, u.email
    FROM friends f
    JOIN users u ON f.user_id = u.user_id
    WHERE f.friend_id = p_user_id AND f.status = 'accepted'
    
    LIMIT p_limit OFFSET p_offset;
END //

DELIMITER ;