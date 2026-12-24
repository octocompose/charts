package forgejo

// Name of the app's own service: the app name with the deployment prefix
// prepended.
_app: "\(values.prefix)\(meta.name)"

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"forgejo-" | string @init(prompt)

	// Timezone the service keeps its log timestamps in.
	timezone: *"Etc/UTC" | string

	// Run a PostgreSQL service next to forgejo instead of the image's own
	// SQLite database, which lives in /data either way.
	database: *false | bool @init(prompt)

	db: {
		name: *"forgejo" | string
		user: *"forgejo" | string
	}

	// Host path for /data (repositories, SQLite database, LFS objects,
	// attachments). Empty mounts the managed "data" volume.
	data: *"" | string @init(prompt)
}
