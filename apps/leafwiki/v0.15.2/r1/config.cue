package leafwiki

values: {
	// Prefix prepended to every service and network name. Volumes are
	// unprefixed: engines prefix volume names with the project name.
	prefix: *"leafwiki-" | string @init(prompt)

	timezone:       *"Etc/UTC" | string @init(prompt)
	allow_insecure: *false | bool       @init(prompt)
	public_access:  *false | bool       @init(prompt)

	enable_revision:       *false | bool    @init(prompt)
	enable_link_refactor:  *true | bool     @init(prompt)
	git_backup:            *false | bool    @init(prompt)
	git_backup_remote:     *"" | string     @init(prompt, on="values.git_backup")
	git_backup_branch:     *"main" | string @init(prompt, on="values.git_backup")
	git_backup_interval:   *"2m" | string   @init(prompt, on="values.git_backup")
	inject_code_in_header: *"" | string
}
