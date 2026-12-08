package immich

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"immich_" | string @init(prompt)

	// Host port the web UI listens on.
	port: *2283 | int & >0 & <=65535

	timezone:  *"Etc/UTC" | string

	// https://docs.immich.app/install/environment-variables/ - IMMICH_LOG_LEVEL
	log_level: *"log" | string

	db: {
		name: *"immich" | string
		user: *"postgres" | string
	}
}
