ALTER TABLE schedules ADD COLUMN kind TEXT NOT NULL DEFAULT 'clock';
ALTER TABLE schedules ADD COLUMN place_name TEXT;
ALTER TABLE schedules ADD COLUMN latitude REAL;
ALTER TABLE schedules ADD COLUMN longitude REAL;
