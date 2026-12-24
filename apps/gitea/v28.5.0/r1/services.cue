package gitea

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
	pg "github.com/octocompose/charts/packages/library/postgres:pkg"
)

// The database password is generated at deploy time, never stored here.
secrets: db_password: {
	environment: "DB_PASSWORD"
	"x-octocompose": generate: "urlsafe:32"
}

// The network (lib/network): values.network holds the CIDR pair and any
// static addresses, prompted at init; the ipam block renders once the pair
// is answered and every answered static becomes an attachment. Services
// attach to the implicit default network otherwise.
values: network: net.#Values

if values.network.subnet != "" && values.network.gateway != "" {
	networks: default: (net.#Network & {s: values.network}).out
}

(net.#Static & {s: values.network}).out

// The published ports (lib/ports): the web UI and ssh clone access, keyed by
// the service's unprefixed name and prompted at init; pt.#Publish renders
// them into compose-spec ports, leaving an empty host side unpublished.
values: ports: "gitea": {
	"3000": pt.#Host & {host: *"3000" | string}
	"22":   pt.#Host & {host: *"222" | string}
}

services: {
	"\(values.prefix)database": pg.tags."v18-alpine" & {
		restart: "unless-stopped"
		volumes: ["database:/var/lib/postgresql/data"]
		environment: {
			POSTGRES_DB:            values.db.name
			POSTGRES_USER:          values.db.user
			POSTGRES_PASSWORD_FILE: "/run/secrets/db_password"
		}
		secrets: ["db_password"]
	}

	"\(_app)": {
		// The -rootless image runs as the unprivileged user it is configured
		// for; keep the runtime user in step with USER_UID/USER_GID.
		image:   "docker.gitea.com/gitea:28.5.0-rootless"
		user:    "1000:1000"
		restart: "unless-stopped"
		// The timezone files are mounted read-only so the container shares
		// the host's zone; TZ carries the same intent for anything that
		// reads the variable.
		volumes: [
			"config:/etc/gitea",
			"data:/var/lib/gitea",
			"/etc/timezone:/etc/timezone:ro",
			"/etc/localtime:/etc/localtime:ro",
		]
		environment: {
			TZ:                       values.timezone
			USER_UID:                 "1000"
			USER_GID:                 "1000"
			GITEA__database__DB_TYPE: "postgres"
			GITEA__database__HOST:    "\(values.prefix)database:5432"
			GITEA__database__NAME:    values.db.name
			GITEA__database__USER:    values.db.user
			GITEA__database__PASSWD:  "${DB_PASSWORD}"
		}
		depends_on: "\(values.prefix)database": {
			condition: "service_healthy"
			restart:   true
		}
		secrets: ["db_password"]
		(pt.#Publish & {s: values.ports[meta.name]}).out
		healthcheck: {
			test:         ["CMD-SHELL", "curl -fsS http://127.0.0.1:3000/api/healthz || exit 1"]
			interval:     "30s"
			timeout:      "5s"
			retries:      3
			start_period: "1m"
		}
	}
}

volumes: {
	"config":   {}
	"data":     {}
	"database": {}
}
