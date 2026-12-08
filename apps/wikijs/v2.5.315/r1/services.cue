package wikijs

import pg "github.com/octocompose/charts/library/postgres/v19-alpine:postgres"

// The postgres password is generated at deploy time, never stored here.
secrets: postgres_password: {
	environment: "POSTGRES_PASSWORD"
	"x-octocompose": generate: "urlsafe:32"
}

services: {
	"\(values.prefix)database": pg.#Service & {
		restart: "unless-stopped"
		volumes: ["\(values.prefix)database:/var/lib/postgresql/data"]
		environment: {
			POSTGRES_DB:       values.db.name
			POSTGRES_USER:     values.db.user
			POSTGRES_PASSWORD: "${POSTGRES_PASSWORD}"
		}
		secrets: ["postgres_password"]
		healthcheck: {
			interval:     "30s"
			timeout:      "10s"
			retries:      3
			start_period: "90s"
		}
	}

	"\(values.prefix)wiki": {
		image:   "ghcr.io/requarks/wiki:\(values.wiki_version)"
		restart: "unless-stopped"
		ports: ["\(values.port):3000"]
		init: true
		depends_on: "\(values.prefix)database": {
			condition: "service_healthy"
			restart:   true
		}
		environment: {
			TZ:       values.timezone
			DB_TYPE:  "postgres"
			DB_HOST:  "\(values.prefix)database"
			DB_PORT:  "5432"
			DB_USER:  values.db.user
			DB_PASS:  "${POSTGRES_PASSWORD}"
			DB_NAME:  values.db.name
		}
		secrets: ["postgres_password"]
		healthcheck: {
			test:     ["CMD", "wget", "-q", "--spider", "http://127.0.0.1:3000"]
			interval: "30s"
			timeout:  "10s"
			retries:  3
		}
	}
}

volumes: "\(values.prefix)database": {}
