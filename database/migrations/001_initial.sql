-- GT CAM
-- Copyright (c) 2026 GT
-- Initial normalized schema migration (non-destructive, MySQL/MariaDB compatible)

CREATE TABLE IF NOT EXISTS `gt_cam_migrations` (
    `version` VARCHAR(32) NOT NULL,
    `applied_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`version`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `gt_cam_zones` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `zone_key` VARCHAR(96) NOT NULL,
    `name` VARCHAR(96) NOT NULL,
    `description` VARCHAR(255) NULL DEFAULT NULL,
    `polygon_json` LONGTEXT NOT NULL,
    `min_z` DOUBLE NOT NULL,
    `max_z` DOUBLE NOT NULL,
    `ground_z` DOUBLE NOT NULL,
    `enabled` TINYINT(1) NOT NULL DEFAULT 1,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gt_cam_zones_key` (`zone_key`),
    KEY `idx_gt_cam_zones_enabled` (`enabled`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `gt_cam_floors` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `floor_key` VARCHAR(96) NOT NULL,
    `zone_id` INT UNSIGNED NOT NULL,
    `name` VARCHAR(96) NOT NULL,
    `level` INT NOT NULL DEFAULT 0,
    `display_order` INT NOT NULL DEFAULT 0,
    `min_z` DOUBLE NOT NULL,
    `max_z` DOUBLE NOT NULL,
    `classification_source` ENUM('auto', 'manual', 'review') NOT NULL DEFAULT 'auto',
    `manual_override` TINYINT(1) NOT NULL DEFAULT 0,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gt_cam_floors_key` (`floor_key`),
    KEY `idx_gt_cam_floors_zone` (`zone_id`, `display_order`),
    CONSTRAINT `fk_gt_cam_floors_zone`
        FOREIGN KEY (`zone_id`) REFERENCES `gt_cam_zones` (`id`)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `gt_cam_cameras` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `camera_key` VARCHAR(96) NOT NULL,
    `floor_id` INT UNSIGNED NOT NULL,
    `name` VARCHAR(96) NOT NULL,
    `description` VARCHAR(255) NULL DEFAULT NULL,
    `model_name` VARCHAR(64) NOT NULL,
    `model_hash` BIGINT NOT NULL,
    `pos_x` DOUBLE NOT NULL,
    `pos_y` DOUBLE NOT NULL,
    `pos_z` DOUBLE NOT NULL,
    `rot_pitch` DOUBLE NOT NULL DEFAULT 0,
    `rot_roll` DOUBLE NOT NULL DEFAULT 0,
    `rot_yaw` DOUBLE NOT NULL DEFAULT 0,
    `interior_id` INT NOT NULL DEFAULT 0,
    `lens_offset_x` DOUBLE NOT NULL DEFAULT 0,
    `lens_offset_y` DOUBLE NOT NULL DEFAULT 0,
    `lens_offset_z` DOUBLE NOT NULL DEFAULT 0,
    `rot_offset_pitch` DOUBLE NOT NULL DEFAULT 0,
    `rot_offset_roll` DOUBLE NOT NULL DEFAULT 0,
    `rot_offset_yaw` DOUBLE NOT NULL DEFAULT 0,
    `horizontal_limit` DOUBLE NOT NULL DEFAULT 45,
    `vertical_min` DOUBLE NOT NULL DEFAULT -45,
    `vertical_max` DOUBLE NOT NULL DEFAULT 15,
    `default_fov` DOUBLE NOT NULL DEFAULT 60,
    `min_zoom` DOUBLE NOT NULL DEFAULT 1,
    `max_zoom` DOUBLE NOT NULL DEFAULT 3,
    `manual_calibration` TINYINT(1) NOT NULL DEFAULT 0,
    `enabled` TINYINT(1) NOT NULL DEFAULT 1,
    `registration_source` ENUM('manual', 'discovery') NOT NULL DEFAULT 'manual',
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gt_cam_cameras_key` (`camera_key`),
    KEY `idx_gt_cam_cameras_floor` (`floor_id`),
    KEY `idx_gt_cam_cameras_spatial` (`model_hash`, `pos_x`, `pos_y`, `pos_z`),
    CONSTRAINT `fk_gt_cam_cameras_floor`
        FOREIGN KEY (`floor_id`) REFERENCES `gt_cam_floors` (`id`)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `gt_cam_zone_access_rules` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `rule_key` VARCHAR(96) NOT NULL,
    `zone_id` INT UNSIGNED NOT NULL,
    `job_id` VARCHAR(64) NOT NULL,
    `rule_type` ENUM('job', 'grade', 'role', 'permission') NOT NULL,
    `provider_id` VARCHAR(64) NULL DEFAULT NULL,
    `match_mode` ENUM('any', 'all') NOT NULL DEFAULT 'any',
    `enabled` TINYINT(1) NOT NULL DEFAULT 1,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gt_cam_access_rules_key` (`rule_key`),
    KEY `idx_gt_cam_access_rules_zone` (`zone_id`, `enabled`),
    KEY `idx_gt_cam_access_rules_job` (`job_id`),
    CONSTRAINT `fk_gt_cam_access_rules_zone`
        FOREIGN KEY (`zone_id`) REFERENCES `gt_cam_zones` (`id`)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `gt_cam_access_rule_grades` (
    `rule_id` INT UNSIGNED NOT NULL,
    `grade` INT NOT NULL,
    PRIMARY KEY (`rule_id`, `grade`),
    CONSTRAINT `fk_gt_cam_arg_rule`
        FOREIGN KEY (`rule_id`) REFERENCES `gt_cam_zone_access_rules` (`id`)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `gt_cam_access_rule_roles` (
    `rule_id` INT UNSIGNED NOT NULL,
    `role_id` VARCHAR(128) NOT NULL,
    PRIMARY KEY (`rule_id`, `role_id`),
    CONSTRAINT `fk_gt_cam_arr_rule`
        FOREIGN KEY (`rule_id`) REFERENCES `gt_cam_zone_access_rules` (`id`)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `gt_cam_access_rule_permissions` (
    `rule_id` INT UNSIGNED NOT NULL,
    `permission_id` VARCHAR(128) NOT NULL,
    PRIMARY KEY (`rule_id`, `permission_id`),
    CONSTRAINT `fk_gt_cam_arp_rule`
        FOREIGN KEY (`rule_id`) REFERENCES `gt_cam_zone_access_rules` (`id`)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
