package isso

// Name of the app's own service: the app name with the deployment prefix
// prepended.
_app: "\(values.prefix)\(meta.name)"

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	// The main service is named after the prefix without its trailing "-".
	prefix: *"isso-" | string @init(prompt)

	// Public host of the site embedding the comments, e.g. https://example.com/
	host: string

	// Public endpoint of the isso server itself, e.g. https://comments.example.com
	public_endpoint: string

	// Admin password for /admin/ - sensitive, set it in your deployment values.
	admin_password: string
}
