package kimai

import (
	mb "github.com/octocompose/charts/library/mariadb/v12:mariadb"
)

// All credentials are generated or prompted at deploy time, never stored here.
secrets: {
	db_password: {
		environment: "DB_PASSWORD"
		"x-octocompose": generate: "urlsafe:32"
	}
	db_root_password: {
		environment: "DB_ROOT_PASSWORD"
		"x-octocompose": generate: "urlsafe:32"
	}
	app_secret: {
		environment: "APP_SECRET"
		"x-octocompose": generate: "urlsafe:64"
	}
	admin_password: {
		environment: "ADMINPASS"
		"x-octocompose": prompt: true
	}
}

services: {
	"\(values.prefix)mariadb": mb.#Service & {
		restart: "unless-stopped"
		volumes: ["\(values.prefix)mariadb:/var/lib/mysql"]
		environment: {
			MARIADB_DATABASE:           values.db.name
			MARIADB_USER:               values.db.user
			MARIADB_PASSWORD_FILE:      "/run/secrets/db_password"
			MARIADB_ROOT_PASSWORD_FILE: "/run/secrets/db_root_password"
		}
		secrets: ["db_password", "db_root_password"]
	}

	"\(_app)": {
		image:   "docker.io/kimai/kimai2:\(values.version)"
		restart: "unless-stopped"
		ports: ["\(values.port):8001"]
		depends_on: "\(values.prefix)mariadb": condition: "service_healthy"
		volumes: ["\(values.prefix)data:/opt/kimai/var"]
		environment: {
			TZ:            values.timezone
			APP_SECRET:    "${APP_SECRET}"
			TRUSTED_HOSTS: values.trusted_hosts
			ADMINMAIL:     values.adminmail
			ADMINPASS:     "${ADMINPASS}"
			DATABASE_URL:  "mysql://\(values.db.user):${DB_PASSWORD}@\(values.prefix)mariadb/\(values.db.name)?charset=utf8mb4&serverVersion=12-mariadb"
		}
		secrets: ["db_password", "app_secret", "admin_password"]
	}
}

volumes: {
	"\(values.prefix)data": {}
	"\(values.prefix)mariadb": {}
}
