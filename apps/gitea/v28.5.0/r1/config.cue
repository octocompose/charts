package gitea

// Name of the app's own service: the app name with the deployment prefix
// prepended.
_app: "\(values.prefix)\(meta.name)"

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"gitea-" | string @init(prompt)

	// Timezone the service keeps its log timestamps in.
	timezone: *"Etc/UTC" | string

	db: {
		name: *"gitea" | string
		user: *"gitea" | string
	}
}
