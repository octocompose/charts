package aptcacherng

import "strings"

// Name of the app's own service/network/volume: the prefix without its
// trailing separator, or the app name when the prefix is empty.
_app: string
if values.prefix == "" {
	_app: "apt-cacher-ng"
}
if values.prefix != "" {
	_app: strings.TrimRight(values.prefix, "-_")
}

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"apt-cacher-ng-" | string @init(prompt)

	// Host port the caching proxy listens on.
	port: *3142 | int & >0 & <=65535
}
