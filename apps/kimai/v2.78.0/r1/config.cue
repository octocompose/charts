package kimai

// Name of the app's own service: the app name with the deployment prefix
// prepended.
_app: "\(values.prefix)\(meta.name)"

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"kimai-" | string @init(prompt)

	timezone:      *"Etc/UTC" | string
	trusted_hosts: *"" | string
	adminmail:     *"admin@example.com" | string

	db: {
		name: *"kimai" | string
		user: *"kimai" | string
	}
}
