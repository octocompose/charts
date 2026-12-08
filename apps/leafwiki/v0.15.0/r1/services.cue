package leafwiki

// The JWT signing secret is generated and the admin password prompted at
// deploy time, never stored here.
secrets: {
	jwt_secret: {
		environment: "JWT_SECRET"
		"x-octocompose": generate: "urlsafe:64"
	}
	admin_password: {
		environment: "ADMIN_PASSWORD"
		"x-octocompose": prompt: true
	}
}

services: "\(values.prefix)wiki": {
	image:   "ghcr.io/perber/leafwiki:v0.15.0"
	restart: "unless-stopped"
	user:    "1000:1000"
	ports: ["\(values.port):8080"]
	volumes: ["\(values.prefix)data:/app/data"]
	environment: {
		TZ:                            values.timezone
		LEAFWIKI_JWT_SECRET:           "${JWT_SECRET}"
		LEAFWIKI_ADMIN_PASSWORD:       "${ADMIN_PASSWORD}"
		LEAFWIKI_ALLOW_INSECURE:       "\(values.allow_insecure)"
		LEAFWIKI_PUBLIC_ACCESS:        "\(values.public_access)"
		LEAFWIKI_ENABLE_REVISION:      "\(values.enable_revision)"
		LEAFWIKI_ENABLE_LINK_REFACTOR: "\(values.enable_link_refactor)"
		LEAFWIKI_GIT_BACKUP:           "\(values.git_backup)"
		LEAFWIKI_GIT_BACKUP_REMOTE:    values.git_backup_remote
		LEAFWIKI_GIT_BACKUP_BRANCH:    values.git_backup_branch
		LEAFWIKI_GIT_BACKUP_INTERVAL:  values.git_backup_interval
		LEAFWIKI_INJECT_CODE_IN_HEADER: values.inject_code_in_header
	}
	secrets: ["jwt_secret", "admin_password"]
}

volumes: "\(values.prefix)data": {}
