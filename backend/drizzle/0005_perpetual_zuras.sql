CREATE TABLE `user_auth_providers` (
	`id` int AUTO_INCREMENT NOT NULL,
	`user_id` int NOT NULL,
	`provider` varchar(32) NOT NULL,
	`provider_user_id` varchar(64) NOT NULL,
	`linked_at` timestamp NOT NULL DEFAULT (now()),
	`last_verified_at` timestamp,
	`verified_by` int,
	CONSTRAINT `user_auth_providers_id` PRIMARY KEY(`id`),
	CONSTRAINT `uq_user_auth_provider_user` UNIQUE(`user_id`,`provider`),
	CONSTRAINT `uq_user_auth_provider_subject` UNIQUE(`provider`,`provider_user_id`)
);
--> statement-breakpoint
CREATE TABLE `simat_link_requests` (
	`id` int AUTO_INCREMENT NOT NULL,
	`provider` varchar(32) NOT NULL DEFAULT 'simat',
	`provider_user_id` varchar(64) NOT NULL,
	`simat_nama` varchar(100) NOT NULL,
	`simat_email` varchar(100) NOT NULL,
	`simat_program_studi` varchar(100) NOT NULL,
	`simat_status_akademik` varchar(50) NOT NULL,
	`target_user_id` int,
	`is_new_account` boolean NOT NULL DEFAULT false,
	`status` enum('PENDING','APPROVED','REJECTED') NOT NULL DEFAULT 'PENDING',
	`requested_at` timestamp NOT NULL DEFAULT (now()),
	`reviewed_by` int,
	`reviewed_at` timestamp,
	`reject_reason` varchar(500),
	CONSTRAINT `simat_link_requests_id` PRIMARY KEY(`id`),
	CONSTRAINT `uq_simat_link_request_subject` UNIQUE(`provider`,`provider_user_id`)
);
--> statement-breakpoint
ALTER TABLE `user_auth_providers` ADD CONSTRAINT `user_auth_providers_user_id_users_id_fk` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE `user_auth_providers` ADD CONSTRAINT `user_auth_providers_verified_by_users_id_fk` FOREIGN KEY (`verified_by`) REFERENCES `users`(`id`) ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE `simat_link_requests` ADD CONSTRAINT `simat_link_requests_target_user_id_users_id_fk` FOREIGN KEY (`target_user_id`) REFERENCES `users`(`id`) ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE `simat_link_requests` ADD CONSTRAINT `simat_link_requests_reviewed_by_users_id_fk` FOREIGN KEY (`reviewed_by`) REFERENCES `users`(`id`) ON DELETE set null ON UPDATE no action;--> statement-breakpoint
CREATE INDEX `idx_simat_link_request_status` ON `simat_link_requests` (`status`);--> statement-breakpoint
CREATE INDEX `idx_simat_link_request_target` ON `simat_link_requests` (`target_user_id`);