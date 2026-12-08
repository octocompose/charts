package immich

import vk "github.com/octocompose/charts/library/valkey/v9:valkey"

// The postgres password is generated at deploy time, never stored here.
// Mounted as a compose secret file; the services read it via *_FILE variables
// (octoctl does not inject secrets as environment variables).
secrets: db_password: {
	file: *"./secrets/db_password" | string
	"x-octocompose": generate: "urlsafe:32"
}

services: {
	"\(values.prefix)server": {
		image:   "ghcr.io/immich-app/immich-server:v3.4.2"
		restart: "unless-stopped"
		ports:   ["\(values.port):2283"]
		volumes: ["\(values.prefix)library:/data"]
		environment: {
			IMMICH_WORKERS_INCLUDE: "api"
			IMMICH_LOG_LEVEL:       values.log_level
			TZ:                     values.timezone
			DB_HOSTNAME:            "\(values.prefix)database"
			DB_DATABASE_NAME:       values.db.name
			DB_USERNAME:            values.db.user
			DB_PASSWORD_FILE:       "/run/secrets/db_password"
		}
		secrets: ["db_password"]
		depends_on: {
			"\(values.prefix)redis": condition: "service_healthy"
			"\(values.prefix)database": {
				condition: "service_healthy"
				restart:   true
			}
			"\(values.prefix)machine-learning": condition: "service_healthy"
			"\(values.prefix)microservices": condition:    "service_healthy"
		}
		healthcheck: {
			test:         ["CMD", "wget", "-q", "--spider", "http://127.0.0.1:2283/api/server/ping"]
			interval:     "10s"
			timeout:      "5s"
			retries:      3
			start_period: "5m"
		}
	}

	"\(values.prefix)microservices": {
		image:   "ghcr.io/immich-app/immich-server:v3.4.2"
		restart: "unless-stopped"
		volumes: ["\(values.prefix)library:/data"]
		environment: {
			IMMICH_WORKERS_EXCLUDE: "api"
			IMMICH_LOG_LEVEL:       values.log_level
			TZ:                     values.timezone
			DB_HOSTNAME:            "\(values.prefix)database"
			DB_DATABASE_NAME:       values.db.name
			DB_USERNAME:            values.db.user
			DB_PASSWORD_FILE:       "/run/secrets/db_password"
		}
		secrets: ["db_password"]
		depends_on: {
			"\(values.prefix)redis": condition: "service_healthy"
			"\(values.prefix)database": {
				condition: "service_healthy"
				restart:   true
			}
		}
		healthcheck: {
			test:         ["CMD", "wget", "-q", "--spider", "http://127.0.0.1:2283/api/server/ping"]
			interval:     "10s"
			timeout:      "5s"
			retries:      3
			start_period: "5m"
		}
	}

	"\(values.prefix)machine-learning": {
		image:   "ghcr.io/immich-app/immich-machine-learning:v3.4.2"
		restart: "unless-stopped"
		volumes: ["\(values.prefix)model-cache:/cache"]
		environment: {
			TZ:               values.timezone
			IMMICH_LOG_LEVEL: values.log_level
		}
		healthcheck: {
			test:         ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:3003')"]
			interval:     "10s"
			timeout:      "5s"
			retries:      3
			start_period: "5m"
		}
	}

	"\(values.prefix)redis": vk.#Service & {
		restart: "unless-stopped"
	}

	"\(values.prefix)database": {
		image:   "ghcr.io/immich-app/postgres:14-vectorchord0.4.3-pgvectors0.2.0"
		restart: "unless-stopped"
		environment: {
			POSTGRES_PASSWORD_FILE: "/run/secrets/db_password"
			POSTGRES_USER:          values.db.user
			POSTGRES_DB:            values.db.name
			POSTGRES_INITDB_ARGS:   "--data-checksums"
		}
		secrets:  ["db_password"]
		volumes:  ["\(values.prefix)postgres:/var/lib/postgresql/data"]
		shm_size: "128mb"
		healthcheck: {
			test:         ["CMD-SHELL", "pg_isready -U $${POSTGRES_USER} -d $${POSTGRES_DB}"]
			interval:     "20s"
			timeout:      "10s"
			retries:      3
			start_period: "5m"
		}
	}
}

volumes: {
	"\(values.prefix)library":     {}
	"\(values.prefix)model-cache": {}
	"\(values.prefix)postgres":    {}
}
