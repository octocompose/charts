package penpot

import (
	pg "github.com/octocompose/charts/library/postgres/v15:postgres"
	rd "github.com/octocompose/charts/library/redis/v7:redis"
)

secrets: {
	penpot_secret_key: {
		file: *"./secrets/penpot_secret_key" | string
		"x-octocompose": generate: "urlsafe:64"
	}
}

services: {
	"\(values.prefix)redis": rd.#Service & {
		networks: ["\(_app)"]
	}

	"\(values.prefix)postgres": pg.#Service & {
		networks: ["\(_app)"]
		volumes: ["\(values.prefix)postgres:/var/lib/postgresql/data"]
		environment: {
			POSTGRES_INITDB_ARGS: "--data-checksums"
			POSTGRES_DB:          values.postgres.db
			POSTGRES_USER:        values.postgres.user
			POSTGRES_PASSWORD:    values.postgres.password
		}
	}

	"\(values.prefix)backend": {
		image:   *"docker.io/penpotapp/backend:2.5.4" | string
		restart: *"always" | string
		networks: ["\(_app)"]
		volumes: ["\(values.prefix)assets:/opt/data/assets"]
		secrets: ["penpot_secret_key"]
		depends_on: {
			"\(values.prefix)postgres": condition: "service_healthy"
			"\(values.prefix)redis": condition:    "service_healthy"
		}
		environment: {
			PENPOT_PUBLIC_URI:                         values.public_uri
			PENPOT_FLAGS:                              values.flags
			PENPOT_HTTP_SERVER_MAX_BODY_SIZE:          "\(values.sizes.max_body)"
			PENPOT_HTTP_SERVER_MAX_MULTIPART_BODY_SIZE: "\(values.sizes.max_multipart_body)"
			PENPOT_DATABASE_URI:                       values.postgres.url
			PENPOT_DATABASE_USERNAME:                  values.postgres.user
			PENPOT_DATABASE_PASSWORD:                  values.postgres.password
			PENPOT_REDIS_URI:                          "redis://\(values.prefix)redis/0"
			PENPOT_ASSETS_STORAGE_BACKEND:             "assets-fs"
			PENPOT_STORAGE_ASSETS_FS_DIRECTORY:        "/opt/data/assets"
			PENPOT_TELEMETRY_ENABLED:                  "false"
			PENPOT_TELEMETRY_REFERER:                  "octocompose"
			PENPOT_SMTP_DEFAULT_FROM:                  values.smtp.from
			PENPOT_SMTP_DEFAULT_REPLY_TO:              values.smtp.reply_to
			PENPOT_SMTP_HOST:                          values.smtp.host
			PENPOT_SMTP_PORT:                          "\(values.smtp.port)"
			PENPOT_SMTP_USERNAME:                      values.smtp.username
			PENPOT_SMTP_PASSWORD:                      values.smtp.password
			PENPOT_SMTP_TLS:                           "\(values.smtp.tls)"
			PENPOT_SMTP_SSL:                           "\(values.smtp.ssl)"
		}
	}

	"\(values.prefix)exporter": {
		image:   *"docker.io/penpotapp/exporter:2.5.4" | string
		restart: *"always" | string
		networks: ["\(_app)"]
		depends_on: {
			"\(values.prefix)redis": condition: "service_healthy"
		}
		environment: {
			PENPOT_PUBLIC_URI: "http://\(values.prefix)frontend:8080"
			PENPOT_REDIS_URI:  "redis://\(values.prefix)redis/0"
		}
	}

	"\(values.prefix)frontend": {
		image:   *"docker.io/penpotapp/frontend:2.5.4" | string
		restart: *"always" | string
		ports: ["\(values.port):8080"]
		volumes: ["\(values.prefix)assets:/opt/data/assets"]
		depends_on: ["\(values.prefix)backend", "\(values.prefix)exporter"]
		networks: ["\(_app)"]
		environment: {
			PENPOT_FLAGS:                              values.flags
			PENPOT_HTTP_SERVER_MAX_BODY_SIZE:          "\(values.sizes.max_body)"
			PENPOT_HTTP_SERVER_MAX_MULTIPART_BODY_SIZE: "\(values.sizes.max_multipart_body)"
			PENPOT_BACKEND_URI:                        "http://\(values.prefix)backend:6060"
			PENPOT_EXPORTER_URI:                       "http://\(values.prefix)exporter:6061"
		}
	}
}

networks: "\(_app)": {}

volumes: {
	"\(values.prefix)postgres": {}
	"\(values.prefix)assets": {}
}
