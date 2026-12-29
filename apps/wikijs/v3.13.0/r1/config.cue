package wikijs

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"wikijs-" | string @init(prompt)

	timezone: *"Etc/UTC" | string

	db: {
		name: *"wiki" | string
		user: *"wiki" | string
	}
}
