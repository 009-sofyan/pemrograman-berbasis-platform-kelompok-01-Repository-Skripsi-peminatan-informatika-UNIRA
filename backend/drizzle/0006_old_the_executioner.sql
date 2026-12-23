-- Migrasi idempoten: menambahkan kolom snapshot foto SIMAT bila belum ada.
-- Tidak ada data lama yang dihapus atau diubah.
DROP PROCEDURE IF EXISTS `__add_simat_thumbnail_column`;--> statement-breakpoint
CREATE PROCEDURE `__add_simat_thumbnail_column`()
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'simat_link_requests'
          AND COLUMN_NAME = 'simat_thumbnail'
    ) THEN
        ALTER TABLE `simat_link_requests`
            ADD `simat_thumbnail` varchar(500);
    END IF;
END;--> statement-breakpoint
CALL `__add_simat_thumbnail_column`();--> statement-breakpoint
DROP PROCEDURE IF EXISTS `__add_simat_thumbnail_column`;
