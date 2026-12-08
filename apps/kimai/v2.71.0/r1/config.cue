package kimai

import "strings"

// Name of the app's own service/network/volume: the prefix without its
// trailing separator, or the app name when the prefix is empty.
_app: string
if values.prefix == "" {
	_app: "kimai"
}
if values.prefix != "" {
	_app: strings.TrimRight(values.prefix, "-_")
}

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"kimai-" | string @init(prompt)

	// Kimai image tag (major track "2" also works).
	version: *"2.71.0" | string

	// Host port the web UI listens on (container port is 8001).
	port: *8080 | int & >0 & <=65535

	timezone:      *"Etc/UTC" | string
	trusted_hosts: *"" | string
	adminmail:     *"admin@example.com" | string

	db: {
		name: *"kimai" | string
		user: *"kimai" | string
	}
}
