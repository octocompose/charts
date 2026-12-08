package ncps

import "strings"

// Name of the app's own service/network/volume: the prefix without its
// trailing separator, or the app name when the prefix is empty.
_app: string
if values.prefix == "" {
	_app: "ncps"
}
if values.prefix != "" {
	_app: strings.TrimRight(values.prefix, "-_")
}

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"ncps-" | string @init(prompt)

	// Host port the cache listens on.
	port: *8501 | int & >0 & <=65535

	// Public hostname clients use to reach this cache.
	hostname: string

	// Upstream caches to pull from, in order.
	upstreams: *[
		{
			url:        "https://attic.xuyh0120.win/lantian"
			public_key: "lantian:EeAUQ+W+6r7EtwnmYjeVwx5kOGEBpjlBfPlzGlTNvHc="
		},
		{
			url:        "https://cache.nixos.org"
			public_key: "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
		},
	] | [...{
		url:        string
		public_key: string
	}]
}
