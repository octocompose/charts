package pdns

import (
	mb "github.com/octocompose/charts/library/mariadb/v12:mariadb"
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
		image:   "docker.io/powerdns/pdns-auth-51:\(values.pdns_version)"
		restart: "unless-stopped"
		depends_on: "\(values.prefix)mariadb": condition: "service_healthy"
		ports: [
			"\(values.dns_port):53/tcp",
			"\(values.dns_port):53/udp",
			"127.0.0.1:\(values.api_port):8081",
		]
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

	"\(values.prefix)dnscrypt-proxy": {
		image:   "docker.io/klutchell/dnscrypt-proxy:main"
		restart: "unless-stopped"
		depends_on: "\(_app)": condition: "service_healthy"
		volumes: ["\(values.prefix)dnscrypt:/storage"]
		configs: [
			{source: "dnscrypt-proxy.toml", target: "/config/dnscrypt-proxy.toml"},
			{source: "forwarding-rules.txt", target: "/config/forwarding-rules.txt"},
		]
	}

	"\(values.prefix)admin": {
		image:   "docker.io/powerdnsadmin/pda-legacy:latest"
		restart: "unless-stopped"
		depends_on: "\(_app)": condition: "service_healthy"
		ports: ["\(values.admin_port):80"]
		environment: {
			SQLALCHEMY_DATABASE_URI: "mysql://\(values.db.user):${DB_PASSWORD}@\(values.prefix)mariadb/\(values.db.admin_name)"
			GUNICORN_TIMEOUT:        "60"
			GUNICORN_WORKERS:        "2"
			GUNICORN_LOGLEVEL:       "INFO"
			OFFLINE_MODE:            "False"
		}
		secrets: ["db_password"]
		volumes: ["\(values.prefix)pdnsadmin:/app/upload"]
		healthcheck: {
			test:         ["CMD", "wget", "-q", "--spider", "http://127.0.0.1:80"]
			interval:     "10s"
			timeout:      "5s"
			retries:      3
			start_period: "1m"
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
		"""

	"forwarding-rules.txt": content: """
		\(values.zone) \(_app)
		"""
}

volumes: {
	"\(values.prefix)mariadb": {}
	"\(values.prefix)pdnsadmin": {}
	"\(values.prefix)dnscrypt": {}
}
