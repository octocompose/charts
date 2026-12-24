package ncps

// Name of the app's own service: the app name with the deployment prefix
// prepended.
_app: "\(values.prefix)\(meta.name)"

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"ncps-" | string @init(prompt)

	// Public hostname clients use to reach this cache.
	hostname: string @init(prompt)

	// Upstream caches to pull from, in order.
	upstreams: *[
		{
			url:        "https://cache.nixos.org"
			public_key: "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
		},
	] | [...{
		url:        string
		public_key: string
	}]
}
