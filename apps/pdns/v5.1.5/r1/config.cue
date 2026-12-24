package pdns

// Name of the app's own service: the app name with the deployment prefix
// prepended.
_app: "\(values.prefix)\(meta.name)"

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"pdns-" | string @init(prompt)

	// Run the pdns-admin web UI next to the authoritative server.
	admin: *true | bool @init(prompt)

	// DNS zone this server is authoritative for.
	zone: string

	db: {
		name:       *"pdns" | string
		user:       *"pdns" | string
		admin_name: *"pdns_admin" | string
	}
}
