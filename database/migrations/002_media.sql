-- GT CAM
-- Copyright (c) 2026 GT
-- Non-destructive migration 002: persistent lens clearance and media metadata storage

CREATE TABLE IF NOT EXISTS `gt_cam_media` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `media_key` VARCHAR(96) NOT NULL,
    `camera_id` INT UNSIGNED NULL DEFAULT NULL,
    `zone_id` INT UNSIGNED NULL DEFAULT NULL,
    `floor_id` INT UNSIGNED NULL DEFAULT NULL,
    `camera_name` VARCHAR(96) NOT NULL,
    `zone_name` VARCHAR(96) NOT NULL,
    `floor_name` VARCHAR(96) NOT NULL,
    `owner_job` VARCHAR(64) NULL DEFAULT NULL,
    `media_type` ENUM('screenshot', 'recording') NOT NULL,
    `title` VARCHAR(128) NOT NULL,
    `storage_provider` VARCHAR(64) NOT NULL DEFAULT 'local',
    `storage_reference` VARCHAR(255) NOT NULL,
    `mime_type` VARCHAR(64) NOT NULL,
    `file_size` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `duration_ms` INT UNSIGNED NOT NULL DEFAULT 0,
    `resolution_width` INT UNSIGNED NOT NULL DEFAULT 0,
    `resolution_height` INT UNSIGNED NOT NULL DEFAULT 0,
    `rotation_json` VARCHAR(128) NULL DEFAULT NULL,
    `zoom` DOUBLE NOT NULL DEFAULT 1.0,
    `capture_status` ENUM('pending', 'recording', 'processing', 'completed', 'failed', 'cancelled') NOT NULL DEFAULT 'pending',
    `processing_error` VARCHAR(255) NULL DEFAULT NULL,
    `captured_by` VARCHAR(64) NOT NULL,
    `captured_by_name` VARCHAR(96) NOT NULL,
    `captured_at` VARCHAR(32) NOT NULL,
    `completed_at` VARCHAR(32) NULL DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gt_cam_media_key` (`media_key`),
    KEY `idx_gt_cam_media_camera` (`camera_id`, `media_type`),
    KEY `idx_gt_cam_media_zone` (`zone_id`, `media_type`),
    KEY `idx_gt_cam_media_owner_job` (`owner_job`, `media_type`, `capture_status`),
    KEY `idx_gt_cam_media_status` (`capture_status`),
    KEY `idx_gt_cam_media_captured_by` (`captured_by`),
    CONSTRAINT `fk_gt_cam_media_camera`
        FOREIGN KEY (`camera_id`) REFERENCES `gt_cam_cameras` (`id`)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT `fk_gt_cam_media_zone`
        FOREIGN KEY (`zone_id`) REFERENCES `gt_cam_zones` (`id`)
        ON DELETE SET NULL ON UPDATE CASCADE,
    CONSTRAINT `fk_gt_cam_media_floor`
        FOREIGN KEY (`floor_id`) REFERENCES `gt_cam_floors` (`id`)
        ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
