const express = require('express');
const sqlite3 = require('sqlite3').verbose();
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const cors = require('cors');
const http = require('http');
const WebSocket = require('ws');

const app = express();
const port = 3000;
const JWT_SECRET = 'your_super_secret_key'; // В реальном приложении храните это в переменных окружения

app.use(cors());
app.use(express.json());

// Настройка базы данных
const db = new sqlite3.Database('./messenger.db', (err) => {
    if (err) {
        console.error(err.message);
    }
    console.log('Connected to the messenger database.');
});

// Создание таблицы пользователей, если она не существует
db.run(`CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    username TEXT UNIQUE NOT NULL,
    password TEXT NOT NULL,
    first_name TEXT,
    last_name TEXT,
    avatar_url TEXT
)`);

// Создание таблицы сообщений
db.run(`CREATE TABLE IF NOT EXISTS messages (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    sender_id INTEGER NOT NULL,
    receiver_id INTEGER NOT NULL,
    message TEXT NOT NULL,
    timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (sender_id) REFERENCES users (id),
    FOREIGN KEY (receiver_id) REFERENCES users (id)
)`);


// История сообщений между двумя пользователями
app.get('/messages', (req, res) => {
    const { userId, peerId, limit = 50, offset = 0 } = req.query;

    if (!userId || !peerId) {
        return res.status(400).json({ error: 'userId and peerId are required' });
    }

    const sql = `
        SELECT * FROM messages
        WHERE (sender_id = ? AND receiver_id = ?) OR (sender_id = ? AND receiver_id = ?)
        ORDER BY timestamp DESC
        LIMIT ? OFFSET ?
    `;

    db.all(sql, [userId, peerId, peerId, userId, limit, offset], (err, rows) => {
        if (err) {
            return res.status(500).json({ error: err.message });
        }
        res.json(rows);
    });
});

// Список последних чатов для пользователя
app.get('/chats', (req, res) => {
    const { userId } = req.query;

    if (!userId) {
        return res.status(400).json({ error: 'userId is required' });
    }

    const sql = `
        SELECT
            u.id as peerId,
            u.username as peerUsername,
            m.message as lastMessage,
            m.timestamp as lastTimestamp
        FROM (
            SELECT
                CASE WHEN sender_id = ? THEN receiver_id ELSE sender_id END AS peer_id,
                MAX(timestamp) as max_ts
            FROM messages
            WHERE sender_id = ? OR receiver_id = ?
            GROUP BY peer_id
        ) latest
        JOIN messages m
            ON ((m.sender_id = ? AND m.receiver_id = latest.peer_id)
                OR (m.sender_id = latest.peer_id AND m.receiver_id = ?))
               AND m.timestamp = latest.max_ts
        JOIN users u ON u.id = latest.peer_id
        ORDER BY m.timestamp DESC
    `;

    db.all(sql, [userId, userId, userId, userId, userId], (err, rows) => {
        if (err) {
            return res.status(500).json({ error: err.message });
        }
        res.json(rows);
    });
});


// Регистрация
app.post('/register', async (req, res) => {
    const { username, password, firstName, lastName, avatarUrl } = req.body;

    if (!username || !password) {
        return res.status(400).json({ error: 'Username and password are required' });
    }

    try {
        const hashedPassword = await bcrypt.hash(password, 10);
        const sql = `INSERT INTO users (username, password, first_name, last_name, avatar_url) VALUES (?, ?, ?, ?, ?)`;

        db.run(sql, [username, hashedPassword, firstName || null, lastName || null, avatarUrl || null], function(err) {
            if (err) {
                // Код 19 - это SQLITE_CONSTRAINT, скорее всего, из-за уникальности username
                if (err.errno === 19) {
                    return res.status(409).json({ error: 'Username already exists' });
                }
                return res.status(500).json({ error: err.message });
            }
            res.status(201).json({ message: 'User created', userId: this.lastID });
        });
    } catch (error) {
        res.status(500).json({ error: 'Server error' });
    }
});

// Логин
app.post('/login', (req, res) => {
    const { username, password } = req.body;

    if (!username || !password) {
        return res.status(400).json({ error: 'Username and password are required' });
    }

    const cleanUsername = username.startsWith('@') ? username.substring(1) : username;

    const sql = `SELECT * FROM users WHERE username = ?`;
    db.get(sql, [cleanUsername], async (err, user) => {
        if (err) {
            return res.status(500).json({ error: err.message });
        }
        if (!user) {
            return res.status(404).json({ error: 'User not found' });
        }

        const isMatch = await bcrypt.compare(password, user.password);
        if (!isMatch) {
            return res.status(400).json({ error: 'Invalid credentials' });
        }
        const token = jwt.sign({ id: user.id, username: user.username }, JWT_SECRET, { expiresIn: '1h' });
        res.json({
            message: 'Logged in successfully',
            token,
            user: {
                id: user.id,
                username: user.username,
                firstName: user.first_name,
                lastName: user.last_name,
                avatarUrl: user.avatar_url
            }
        });
    });
});

// Поиск пользователя
app.get('/search', (req, res) => {
    let { username } = req.query;
    if (!username) {
        return res.status(400).json({ error: 'Username query parameter is required' });
    }

    if (username.startsWith('@')) {
        username = username.substring(1);
    }

    const sql = `SELECT id, username FROM users WHERE username LIKE ?`;
    db.all(sql, [`%${username}%`], (err, rows) => {
        if (err) {
            return res.status(500).json({ error: err.message });
        }
        res.json(rows.map(r => ({
            id: r.id,
            username: r.username,
            firstName: r.first_name,
            lastName: r.last_name,
            avatarUrl: r.avatar_url
        })));
    });
});

// Получить/обновить профиль текущего пользователя
app.get('/profile/:id', (req, res) => {
    const { id } = req.params;
    const sql = `SELECT id, username, first_name, last_name, avatar_url FROM users WHERE id = ?`;
    db.get(sql, [id], (err, user) => {
        if (err) return res.status(500).json({ error: err.message });
        if (!user) return res.status(404).json({ error: 'User not found' });
        res.json({
            id: user.id,
            username: user.username,
            firstName: user.first_name,
            lastName: user.last_name,
            avatarUrl: user.avatar_url
        });
    });
});

app.put('/profile/:id', (req, res) => {
    const { id } = req.params;
    const { firstName, lastName, avatarUrl } = req.body;
    const sql = `UPDATE users SET first_name = ?, last_name = ?, avatar_url = ? WHERE id = ?`;
    db.run(sql, [firstName || null, lastName || null, avatarUrl || null, id], function(err) {
        if (err) return res.status(500).json({ error: err.message });
        
        // После обновления, получаем и возвращаем обновленные данные
        const getSql = `SELECT id, username, first_name, last_name, avatar_url FROM users WHERE id = ?`;
        db.get(getSql, [id], (err, user) => {
            if (err) return res.status(500).json({ error: err.message });
            if (!user) return res.status(404).json({ error: 'User not found' });
            res.status(200).json({
                id: user.id,
                username: user.username,
                firstName: user.first_name,
                lastName: user.last_name,
                avatarUrl: user.avatar_url
            });
        });
    });
});

const server = http.createServer(app);
const wss = new WebSocket.Server({ server });

// Хранение подключенных клиентов (userId -> WebSocket)
const clients = new Map();

wss.on('connection', (ws, req) => {
    // Пример: /?token=your_jwt_token
    const token = req.url.split('?token=')[1];
    let userId;

    if (!token) {
        ws.close(1008, 'Token required');
        return;
    }

    try {
        const decoded = jwt.verify(token, JWT_SECRET);
        userId = decoded.id;
        clients.set(userId, ws);
        console.log(`Client ${userId} connected`);
    } catch (error) {
        ws.close(1008, 'Invalid token');
        return;
    }

    ws.on('message', (message) => {
        try {
            const data = JSON.parse(message);
            // data = { receiverId: 2, text: 'Hello!' }
            const { receiverId, text } = data;

            if (!receiverId || !text) return;

            const receiverSocket = clients.get(receiverId);

            const sql = `INSERT INTO messages (sender_id, receiver_id, message) VALUES (?, ?, ?)`;
            db.run(sql, [userId, receiverId, text], function(err) {
                if (err) {
                    console.error('Failed to save message:', err);
                    return;
                }

                const messageData = {
                    senderId: userId,
                    receiverId: receiverId,
                    text: text,
                    timestamp: new Date().toISOString()
                };

                // Если получатель онлайн, отправляем ему сообщение
                if (receiverSocket && receiverSocket.readyState === WebSocket.OPEN) {
                    receiverSocket.send(JSON.stringify(messageData));
                }

                // Отправляем подтверждение отправителю
                ws.send(JSON.stringify({ ...messageData, status: 'sent' }));
            });

        } catch (e) {
            console.error('Failed to process message:', e);
        }
    });

    ws.on('close', () => {
        clients.delete(userId);
        console.log(`Client ${userId} disconnected`);
    });
});


server.listen(port, () => {
    console.log(`Server with WebSocket is running on http://localhost:${port}`);
});

// Отключаем интерактивный режим консоли
process.stdin.pause();
