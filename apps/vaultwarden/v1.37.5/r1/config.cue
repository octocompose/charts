package vaultwarden

// Name of the app's own service: the app name with the deployment prefix
// prepended.
_app: "\(values.prefix)\(meta.name)"

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"vaultwarden-" | string @init(prompt)

	// Public URL the clients and the web vault reach the server at, scheme
	// included, e.g. https://vault.example.com. Vaultwarden derives its
	// WebAuthn and invite links from it.
	domain: string

	// Allow self-service account creation from the web vault.
	signups: *false | bool @init(prompt)

	// Timezone the service keeps its log timestamps in.
	timezone: *"Etc/UTC" | string

	// Host path for /data (SQLite database, attachments, sends, RSA keys).
	// Empty mounts the managed "data" volume.
	data: *"" | string @init(prompt)
}
