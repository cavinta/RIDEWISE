const express = require('express');
const { Pool } = require('pg');
const cors = require('cors');
const multer = require('multer');
require('dotenv').config();

const app = express();
const port = 5000;

// Multer configuration for memory storage
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024 }, // 5MB limit
  fileFilter: (req, file, cb) => {
    console.log(`UPLOAD: Receiving file: ${file.originalname}, Mimetype: ${file.mimetype}`);
    // Allow all images and common stream types from emulators
    cb(null, true);
  }
});

// Enable CORS and JSON parsing
app.use(cors());
app.use(express.json({ limit: '50mb' }));

// Request Logger
app.use((req, res, next) => {
  console.log(`[${new Date().toISOString()}] ${req.method} ${req.url}`);
  next();
});

// Environment Check (Only Database is required now)
const requiredEnv = ['DB_NAME', 'DB_PASSWORD'];
requiredEnv.forEach(env => {
  if (!process.env[env] || process.env[env].includes('YOUR_')) {
    console.warn(`WARNING: Environment variable ${env} is missing or has a placeholder value in .env`);
  }
});

// PostgreSQL Pool
const pool = new Pool({
  user: process.env.DB_USER || 'postgres',
  host: process.env.DB_HOST || 'localhost',
  database: process.env.DB_NAME,
  password: process.env.DB_PASSWORD,
  port: parseInt(process.env.DB_PORT || "5432"),
});

// Initialize Database
const initDb = async () => {
  try {
    const client = await pool.connect();
    console.log(`DATABASE: Connected to ${process.env.DB_NAME}`);

    // Create identity_verifications table
    await client.query(`
      CREATE TABLE IF NOT EXISTS identity_verifications (
          verification_id SERIAL PRIMARY KEY,
          first_name VARCHAR(100),
          last_name VARCHAR(100),
          date_of_birth DATE,
          id_type VARCHAR(50),
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    `);

    // Create user_faces table
    await client.query(`
      CREATE TABLE IF NOT EXISTS user_faces (
          verification_id INTEGER PRIMARY KEY
              REFERENCES identity_verifications(verification_id) ON DELETE CASCADE,
          face_image BYTEA NOT NULL,
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    `);

    console.log('DATABASE: Tables "identity_verifications" and "user_faces" are ready.');
    client.release();
  } catch (err) {
    console.error('DATABASE ERROR:', err.message);
  }
};
initDb();

/**
 * Health Check
 */
app.get('/', (req, res) => {
  res.send('Ridee Backend is running in BYPASS MODE...');
});

/**
 * Save Face Image Endpoint
 */
app.post('/save-face/:verification_id', upload.single('face'), async (req, res) => {
  const { verification_id } = req.params;

  if (!req.file) {
    return res.status(400).json({ success: false, message: 'No image uploaded.' });
  }

  try {
    const client = await pool.connect();
    try {
      const checkResult = await client.query(
        'SELECT verification_id FROM identity_verifications WHERE verification_id = $1',
        [verification_id]
      );

      if (checkResult.rows.length === 0) {
        return res.status(404).json({ success: false, message: 'Invalid verification_id.' });
      }

      const query = `
        INSERT INTO user_faces (verification_id, face_image)
        VALUES ($1, $2)
        ON CONFLICT (verification_id) DO UPDATE SET face_image = EXCLUDED.face_image
        RETURNING verification_id
      `;
      const values = [verification_id, req.file.buffer];

      await client.query(query, values);
      console.log(`DATABASE: Face image saved for verification_id ${verification_id}`);

      res.status(200).json({
        success: true,
        message: 'Face image saved successfully.',
        verification_id: verification_id
      });
    } finally {
      client.release();
    }
  } catch (error) {
    console.error('SAVE FACE ERROR:', error.message);
    res.status(500).json({ success: false, message: 'Database error: ' + error.message });
  }
});

/**
 * Face Verification & Registration Endpoint (BYPASS MODE)
 */
app.post('/register', async (req, res) => {
  const { user_data } = req.body;

  try {
    const firstName = user_data['Given Name'] || user_data['First Name'] || 'Unknown';
    const lastName = user_data['Last Name'] || user_data['Surname'] || 'Unknown';
    const dobInput = user_data['Date of Birth'] || user_data['Birth Date'];

    console.log(`REGISTER: (BYPASS) Auto-verifying identity for ${firstName} ${lastName}`);

    const client = await pool.connect();
    try {
      let dob = null;
      if (dobInput) {
        const parsedDate = new Date(dobInput);
        if (!isNaN(parsedDate.getTime())) {
          dob = parsedDate.toISOString().split('T')[0];
        } else {
          dob = dobInput.replace(/[\/\.]/g, '-');
        }
      }

      const query = `
        INSERT INTO identity_verifications (first_name, last_name, date_of_birth, id_type)
        VALUES ($1, $2, $3, $4) RETURNING verification_id
      `;
      const values = [
        firstName,
        lastName,
        dob,
        user_data['id_type'] || 'National identity card'
      ];

      const result = await client.query(query, values);
      console.log('REGISTRATION: Success. Entry ID:', result.rows[0].verification_id);

      res.status(201).json({
        success: true,
        verification_id: result.rows[0].verification_id,
        similarity: 100.0 // Mocked similarity
      });
    } finally {
      client.release();
    }
  } catch (error) {
    console.error('REGISTRATION ERROR:', error.message);
    res.status(500).json({ success: false, message: error.message });
  }
});

// Error handling middleware
app.use((err, req, res, next) => {
  if (err instanceof multer.MulterError) {
    return res.status(400).json({ success: false, message: err.message });
  } else if (err) {
    return res.status(400).json({ success: false, message: err.message });
  }
  next();
});

app.listen(port, '0.0.0.0', () => {
  console.log(`Server listening on http://0.0.0.0:${port} (BYPASS MODE)`);
});
