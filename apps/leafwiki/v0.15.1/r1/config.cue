package leafwiki

values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"leafwiki-" | string @init(prompt)

	// Host port the wiki listens on (container port is 8080).
	port: *8080 | int & >0 & <=65535

	timezone:       *"Etc/UTC" | string
	allow_insecure: *false | bool
	public_access:  *true | bool

	enable_revision:        *false | bool
	enable_link_refactor:   *true | bool
	git_backup:             *false | bool
	git_backup_remote:      *"" | string
	git_backup_branch:      *"main" | string
	git_backup_interval:    *"2m" | string
	inject_code_in_header:  *"" | string
}
