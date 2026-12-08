package pdns

import "strings"

// Name of the app's own service/network/volume: the prefix without its
// trailing separator, or the app name when the prefix is empty.
_app: string
if values.prefix == "" {
	_app: "pdns"
}
if values.prefix != "" {
	_app: strings.TrimRight(values.prefix, "-_")
}

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"pdns-" | string @init(prompt)

	// PowerDNS authoritative image tag (pdns-auth-51 track).
	pdns_version: *"5.1.5" | string

	// DNS zone this server is authoritative for.
	zone: string

	// Host ports: DNS (tcp+udp 53), PowerDNS API (8081), pdns-admin UI (80).
	dns_port:  *53 | int & >0 & <=65535
	api_port:  *8081 | int & >0 & <=65535
	admin_port: *8080 | int & >0 & <=65535

	db: {
		name:       *"pdns" | string
		user:       *"pdns" | string
		admin_name: *"pdns_admin" | string
	}
}
