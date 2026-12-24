package penpot

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
	"strings"

	pg "github.com/octocompose/charts/packages/library/postgres:pkg"
	vk "github.com/octocompose/charts/packages/library/valkey:pkg"
)

// The enable-smtp / enable-mcp flags follow their feature toggles.
_flags1: values.flags
if values.smtp.enabled && !strings.Contains(values.flags, "enable-smtp") {
	_flags1: "\(values.flags) enable-smtp"
}
_flags: _flags1
if values.mcp && !strings.Contains(_flags1, "enable-mcp") {
	_flags: "\(_flags1) enable-mcp"
}

secrets: {
	penpot_secret_key: {
		"x-octocompose": generate: "urlsafe:64"
	}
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

// The published ports (lib/ports): values.ports holds each publishing
// service's bindings, keyed by the service's unprefixed name and filled
// from pt.#Host with the chart's default host side, prompted at init;
// pt.#Publish renders them into compose-spec ports, leaving an empty host
// side unpublished.
values: ports: "frontend": {
	"8080": pt.#Host & {host: *"9001" | string}
}

// The postgres package's publishable ports (lib/ports via
// packages/library/postgres): bound the same way, under the
// service's unprefixed name.
values: ports: postgres: (pg.tags."v15" & {}).#Ports

// The valkey package's publishable ports (lib/ports via
// packages/library/valkey): bound the same way, under the
// service's unprefixed name.
values: ports: valkey: (vk.tags."v8" & {}).#Ports

services: {
	"\(values.prefix)valkey": vk.tags."v8" & {
		networks: ["default"]
		environment: {
			VALKEY_EXTRA_FLAGS: values.valkey.extra_flags
		}
	}

	"\(values.prefix)postgres": pg.tags."v15" & {
		networks: ["default"]
		volumes:  ["postgres_v15:/var/lib/postgresql/data"]
		environment: {
			POSTGRES_INITDB_ARGS: "--data-checksums"
			POSTGRES_DB:          values.postgres.db
			POSTGRES_USER:        values.postgres.user
			POSTGRES_PASSWORD:    values.postgres.password
		}
	}

	"\(values.prefix)backend": {
		image:    *"docker.io/penpotapp/backend:2.19.5" | string
		restart:  *"always" | string
		networks: ["default"]
		volumes:  ["assets:/opt/data/assets"]
		secrets:  ["penpot_secret_key"]
		depends_on: {
			"\(values.prefix)postgres": condition: "service_healthy"
			"\(values.prefix)valkey": condition:   "service_healthy"
		}
		environment: {
			PENPOT_FLAGS:                               _flags
			PENPOT_PUBLIC_URI:                          values.public_uri
			PENPOT_HTTP_SERVER_MAX_BODY_SIZE:           "\(values.sizes.max_body)"
			PENPOT_HTTP_SERVER_MAX_MULTIPART_BODY_SIZE: "\(values.sizes.max_multipart_body)"
			PENPOT_SECRET_KEY:                          values.secret_key
			if values.admin_console {
				PENPOT_ADMIN_CONSOLE_URI: "http://\(values.prefix)admin-console:3000"
			}
			PENPOT_DATABASE_URI:                 values.postgres.url
			PENPOT_DATABASE_USERNAME:            values.postgres.user
			PENPOT_DATABASE_PASSWORD:            values.postgres.password
			PENPOT_REDIS_URI:                    "redis://\(values.prefix)valkey/0"
			PENPOT_OBJECTS_STORAGE_BACKEND:      "fs"
			PENPOT_OBJECTS_STORAGE_FS_DIRECTORY: "/opt/data/assets"
			PENPOT_TELEMETRY_ENABLED:            "false"
			if values.smtp.enabled {
				PENPOT_SMTP_DEFAULT_FROM:     values.smtp.from
				PENPOT_SMTP_DEFAULT_REPLY_TO: values.smtp.reply_to
				PENPOT_SMTP_HOST:             values.smtp.host
				PENPOT_SMTP_PORT:             "\(values.smtp.port)"
				PENPOT_SMTP_USERNAME:         values.smtp.username
				PENPOT_SMTP_PASSWORD:         values.smtp.password
				PENPOT_SMTP_TLS:              "\(values.smtp.tls)"
				PENPOT_SMTP_SSL:              "\(values.smtp.ssl)"
			}
		}
	}

	if values.admin_console {
		"\(values.prefix)admin-console": {
			image:    *"docker.io/penpotapp/admin-console:2.19.5" | string
			restart:  *"always" | string
			networks: ["default"]
			depends_on: {
				"\(values.prefix)postgres": condition: "service_healthy"
			}
			environment: {
				PENPOT_PUBLIC_URI:        values.public_uri
				PENPOT_SECRET_KEY:        values.secret_key
				PENPOT_DATABASE_URI:      values.postgres.url
				PENPOT_DATABASE_USERNAME: values.postgres.user
				PENPOT_DATABASE_PASSWORD: values.postgres.password
				PENPOT_INTERNAL_URI:      "http://\(values.prefix)frontend:8080"
			}
		}
	}

	if values.mcp {
		"\(values.prefix)mcp": {
			image:    *"docker.io/penpotapp/mcp:2.19.5" | string
			restart:  *"always" | string
			networks: ["default"]
		}
	}

	if values.exporter {
		"\(values.prefix)exporter": {
			image:    *"docker.io/penpotapp/exporter:2.19.5" | string
			restart:  *"always" | string
			networks: ["default"]
			depends_on: {
				"\(values.prefix)valkey": condition: "service_healthy"
			}
			environment: {
				PENPOT_FLAGS:        _flags
				PENPOT_SECRET_KEY:   values.secret_key
				PENPOT_PUBLIC_URI:   values.public_uri
				PENPOT_INTERNAL_URI: "http://\(values.prefix)frontend:8080"
				PENPOT_REDIS_URI:    "redis://\(values.prefix)valkey/0"
			}
		}
	}

	"\(values.prefix)frontend": {
		image:   *"docker.io/penpotapp/frontend:2.19.5" | string
		restart: *"always" | string
		(pt.#Publish & {s: values.ports["frontend"]}).out
		volumes: ["assets:/opt/data/assets"]
		depends_on: {
			"\(values.prefix)backend": condition: "service_started"
			if values.admin_console {
				"\(values.prefix)admin-console": condition: "service_started"
			}
			if values.mcp {
				"\(values.prefix)mcp": condition: "service_started"
			}
			if values.exporter {
				"\(values.prefix)exporter": condition: "service_started"
			}
		}
		networks: ["default"]
		environment: {
			PENPOT_FLAGS:                               _flags
			PENPOT_PUBLIC_URI:                          values.public_uri
			PENPOT_HTTP_SERVER_MAX_BODY_SIZE:           "\(values.sizes.max_body)"
			PENPOT_HTTP_SERVER_MAX_MULTIPART_BODY_SIZE: "\(values.sizes.max_multipart_body)"
			if values.admin_console {
				PENPOT_ADMIN_CONSOLE_URI: "http://\(values.prefix)admin-console:3000"
			}
		}
	}
}

networks: default: {}

volumes: {
	"postgres_v15": {}
	"assets":       {}
}
