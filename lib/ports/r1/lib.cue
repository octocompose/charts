// Package ports is the published-ports library: the compose-spec rendering
// of a chart's host-side port bindings. Charts declare the bindings per
// service in their own values block — keyed by the service's unprefixed
// name, so the deployment prefix cannot misbind them — with each entry
// keyed by the container side, as port[/proto], and built from #Host with
// the chart's default host side. Charts render each publishing service's
// list with #Publish.
//
// Init prompts every binding's host side, with the chart's default as the
// prompt default: answer a bare port to publish on all interfaces, or
// addr:port to bind one. The explicit empty answer leaves the port
// unpublished; an empty default means the port is unpublished by default.
package ports

// #Host is one binding's host side: fill `host` with the chart's default,
// as [addr:]port, or with empty for an unpublished port.
#Host: {
	host: string & =~#"^(|((([0-9]{1,3}\.){3}[0-9]{1,3}):)?[0-9]{1,5})$"# @init(publish)
}

// #Publish renders one service's published ports: fill `s` with the
// service's entry map (container port[/proto] -> a #Host binding), and
// embed `out` in the service's body. An entry with an empty host side
// renders nothing, so an explicitly cleared port stays unpublished, and a
// service with no answered port carries no ports at all.
#Publish: {
	s: {[string]: {host: string}}
	out: {
		_bindings: [for container, e in s if e.host != "" {"\(e.host):\(container)"}]
		if len(_bindings) > 0 {
			ports: _bindings
		}
	}
}
