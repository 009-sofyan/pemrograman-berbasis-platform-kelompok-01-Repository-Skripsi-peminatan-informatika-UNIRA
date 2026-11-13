-- Migrasi idempoten: aman dijalankan ulang pada database yang sudah memiliki
-- sebagian/seluruh kolom. Tidak ada data lama yang dihapus atau diubah.
DROP PROCEDURE IF EXISTS `__add_avatar_and_review_columns`;--> statement-breakpoint
CREATE PROCEDURE `__add_avatar_and_review_columns`()
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'users'
          AND COLUMN_NAME = 'avatar_url'
    ) THEN
        ALTER TABLE `users` ADD `avatar_url` varchar(500);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'skripsi'
          AND COLUMN_NAME = 'reject_reason'
    ) THEN
        ALTER TABLE `skripsi` ADD `reject_reason` varchar(500);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'skripsi'
          AND COLUMN_NAME = 'reviewed_by'
    ) THEN
        ALTER TABLE `skripsi` ADD `reviewed_by` int;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'skripsi'
          AND COLUMN_NAME = 'reviewed_at'
    ) THEN
        ALTER TABLE `skripsi` ADD `reviewed_at` timestamp;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'skripsi'
          AND COLUMN_NAME = 'submitted_at'
    ) THEN
        ALTER TABLE `skripsi` ADD `submitted_at` timestamp;
    END IF;
END;--> statement-breakpoint
CALL `__add_avatar_and_review_columns`();--> statement-breakpoint
DROP PROCEDURE IF EXISTS `__add_avatar_and_review_columns`;
