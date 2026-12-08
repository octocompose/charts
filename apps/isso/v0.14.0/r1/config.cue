package isso

import "strings"

// Name of the app's own service/network/volume: the prefix without its
// trailing separator, or the app name when the prefix is empty.
_app: string
if values.prefix == "" {
	_app: "isso"
}
if values.prefix != "" {
	_app: strings.TrimRight(values.prefix, "-_")
}

values: {
	// Prefix prepended to every service, network, and volume name.
	// The main service is named after the prefix without its trailing "-".
	prefix: *"isso-" | string @init(prompt)

	// Host port the comment server listens on.
	port: *8080 | int & >0 & <=65535

	// Public host of the site embedding the comments, e.g. https://example.com/
	host: string

	// Public endpoint of the isso server itself, e.g. https://comments.example.com
	public_endpoint: string

	// Admin password for /admin/ - sensitive, set it in your deployment values.
	admin_password: string
}
