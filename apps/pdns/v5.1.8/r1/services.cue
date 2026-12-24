package pdns

import (
	"strings"

	dp "github.com/octocompose/charts/packages/klutchell/dnscrypt-proxy:pkg"
	mb "github.com/octocompose/charts/packages/library/mariadb:pkg"
	pda "github.com/octocompose/charts/packages/powerdnsadmin/pda-legacy:pkg"
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
)

// DB passwords and the PowerDNS API key are generated at deploy time.
secrets: {
	db_password: {
		environment: "DB_PASSWORD"
		"x-octocompose": generate: "urlsafe:32"
	}
	db_root_password: {
		environment: "DB_ROOT_PASSWORD"
		"x-octocompose": generate: "urlsafe:32"
	}
	api_key: {
		environment: "API_KEY"
		"x-octocompose": generate: "urlsafe:32"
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
// pt.#Publish renders them into compose-spec ports, leaving an empty
// host side unpublished.
values: ports: {
	"pdns": {
		// The DNS host port, tcp and udp.
		"53/tcp": pt.#Host & {host: *"53" | string}
		"53/udp": pt.#Host & {host: *"53" | string}
		// The PowerDNS API, bound to localhost only.
		"8081": pt.#Host & {host: *"127.0.0.1:8081" | string}
	}
	"admin": {
		// The pdns-admin web UI host port.
		"80": pt.#Host & {host: *"8080" | string}
	} @init(on="values.admin")
}

// The mariadb package's publishable ports (lib/ports via
// packages/library/mariadb): bound the same way, under the service's
// unprefixed name.
values: ports: mariadb: (mb.tags."v12" & {}).#Ports

services: {
	"\(values.prefix)mariadb": mb.tags."v12" & {
		restart: "unless-stopped"
		volumes: ["mariadb:/var/lib/mysql", "mariadb-init:/docker-entrypoint-initdb.d"]
		environment: {
			MARIADB_DATABASE:           values.db.name
			MARIADB_USER:               values.db.user
			MARIADB_PASSWORD_FILE:      "/run/secrets/db_password"
			MARIADB_ROOT_PASSWORD_FILE: "/run/secrets/db_root_password"
		}

		// First-boot bootstrap, idempotent by construction: the pre_start
		// (the pdns-auth image carries the schema) only writes the init
		// files into the mariadb-init volume, and the mariadb entrypoint
		// runs /docker-entrypoint-initdb.d exclusively against a fresh
		// data directory — an existing database is never touched. It also
		// creates values.db.name and values.db.user itself, so the init
		// files only carry the schema and the admin database.
		pre_start: [
			{
				image: "docker.io/powerdns/pdns-auth-51:5.1.8"
				user:  "0"
				// The image's ENTRYPOINT is pdns_server, which would parse
				// the command as its own arguments: the hook takes the
				// shell as its entrypoint.
				entrypoint: ["/bin/sh"]
				command: ["-c",
					"{ echo 'USE `\(values.db.name)`;'; cat /usr/local/share/doc/pdns/schema.mysql.sql; } > /docker-entrypoint-initdb.d/01-pdns-schema.sql"]
			},
			if values.admin {
				image:      "docker.io/powerdns/pdns-auth-51:5.1.8"
				user:       "0"
				entrypoint: ["/bin/sh"]
				command: ["-c", """
					cat > /docker-entrypoint-initdb.d/02-pdns-admin.sql <<'EOF'
					CREATE DATABASE IF NOT EXISTS \(values.db.admin_name) CHARACTER SET utf8mb4;
					GRANT ALL PRIVILEGES ON \(values.db.admin_name).* TO '\(values.db.user)'@'%';
					FLUSH PRIVILEGES;
					EOF
					"""]
			},
		]
		(pt.#Publish & {s: values.ports.mariadb}).out
		secrets: ["db_password", "db_root_password"]
	}

	"\(_app)": {
		image:   "docker.io/powerdns/pdns-auth-51:5.1.8"
		restart: "unless-stopped"
		// The server binds :53 in-container; the image's user cannot under
		// rootless runtimes (cap_add/sysctls do not reach them), so run as
		// root and let it bind before anything else needs the port.
		user: "0"
		depends_on: "\(values.prefix)mariadb": condition: "service_healthy"
		(pt.#Publish & {s: values.ports[meta.name]}).out

		// The DNS zone, created only when it does not exist yet.
		post_start: [{
			command: ["/bin/sh", "-c",
				"pdnsutil zone list-all | grep -qx '\(values.zone)' || pdnsutil zone create '\(values.zone)'"]
		}]
		configs: [{
			source: "pdns.conf"
			target: "/etc/powerdns/pdns.conf"
		}]
		secrets: ["db_password", "api_key"]
		healthcheck: {
			test:     ["CMD", "pdns_control", "rping"]
			interval: "15s"
			timeout:  "5s"
			retries:  5
		}
	}

	"\(values.prefix)dnscrypt-proxy": dp.tags."v2" & {
		// Binds :53 in-container; rootless runtimes cannot grant the image's
		// user the cap, so run as root (dnscrypt-proxy keeps no privileges
		// after binding).
		user:    "0"
		restart: "unless-stopped"
		depends_on: "\(_app)": condition: "service_healthy"
		volumes: ["dnscrypt:/storage"]
		configs: [
			{source: "dnscrypt-proxy.toml", target: "/config/dnscrypt-proxy.toml"},
			{source: "forwarding-rules.txt", target: "/config/forwarding-rules.txt"},
		]
	}

	if values.admin {
		// The pda-legacy package carries image, restart and healthcheck;
		// the chart wires the environment, the upload volume and the port
		// publishing.
		"\(values.prefix)admin": pda.tags."v2026" & {
			depends_on: "\(_app)": condition: "service_healthy"
			(pt.#Publish & {s: values.ports["admin"]}).out
			environment: {
				SQLALCHEMY_DATABASE_URI: "mysql://\(values.db.user):${DB_PASSWORD}@\(values.prefix)mariadb/\(values.db.admin_name)"
				GUNICORN_TIMEOUT:        "60"
				GUNICORN_WORKERS:        "2"
				GUNICORN_LOGLEVEL:       "INFO"
				OFFLINE_MODE:            "False"
			}
			secrets: ["db_password"]
			volumes: ["pdnsadmin:/app/upload"]
		}
	}
}

configs: {
	"pdns.conf": content: """
		local-address=0.0.0.0,::
		launch=gmysql
		gmysql-host=\(values.prefix)mariadb
		gmysql-port=3306
		gmysql-dbname=\(values.db.name)
		gmysql-user=\(values.db.user)
		gmysql-password=${DB_PASSWORD}

		api=yes
		api-key=${API_KEY}
		webserver=yes
		webserver-address=0.0.0.0
		webserver-port=8081
		webserver-allow-from=0.0.0.0/0

		default-ttl=3600
		disable-syslog=yes
		loglevel=4
		"""

	"dnscrypt-proxy.toml": content: """
		listen_addresses = ['0.0.0.0:53']
		max_clients = 500
		ipv4_servers = true
		ipv6_servers = false
		dnscrypt_servers = true
		doh_servers = true
		require_dnssec = true
		require_nolog = true
		require_nofilter = true
		timeout = 2500
		keepalive = 30
		log_level = 2
		log_file = '/dev/stderr'
		use_syslog = false
		forwarding_rules = '/config/forwarding-rules.txt'

		[sources]
		[sources.public-resolvers]
		urls = ['https://raw.githubusercontent.com/DNSCrypt/dnscrypt-resolvers/master/v3/public-resolvers.md']
		cache_file = '/storage/public-resolvers.md'
		minisign_key = 'RWQf6LRCGA9i53mlYecO4IzT51TGPpvWucNSCh1CBM0QTaLn73Y7GFO3'
		refresh_delay = 73
		"""

	// dnscrypt-proxy's forwarding rules take an IP, never a container
	// name: the rule exists only while the authoritative server holds a
	// static address on the network, and stays empty (everything upstream)
	// without one.
	"forwarding-rules.txt": content: strings.Join([for name, cfg in values.network.static if name == _app && cfg.ipv4 != "" {
		"\(values.zone) \(cfg.ipv4)"
	}], "\n")
}

volumes: {
	"mariadb": {}
	// The mariadb first-boot bootstrap files (see the mariadb service's
	// pre_start); never carries state.
	"mariadb-init": {}
	"dnscrypt":     {}
	if values.admin {
		"pdnsadmin": {}
	}
}
