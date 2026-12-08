package wikijs

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"wikijs-" | string @init(prompt)

	wiki_version: *"2.5.315" | string

	// Host port the wiki listens on (container port is 3000).
	port: *3000 | int & >0 & <=65535

	timezone: *"Etc/UTC" | string

	db: {
		name: *"wiki" | string
		user: *"wiki" | string
	}
}
