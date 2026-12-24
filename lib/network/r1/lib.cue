// Package network is the network library: the compose-spec rendering of one
// managed network with a CIDR, plus optional static addresses for the
// services attached to it. Charts import it by module path and wire it into
// their own values and compose output; the engine derives the rest itself
// (incus-compose builds ipv4.address from the ipam pair and the gateway role
// from it, and NAT defaults on).
package network

// #Values is the prompted pair a chart embeds into its own values block;
// open so charts add their per-service static fields next to it.
#Values: {
	// The network's CIDR, as in compose-spec ipam; incus-compose builds the
	// network's ipv4.address from it. Static addresses need it. Travels with
	// the gateway: set both or neither. Empty means auto-assign.
	subnet: *"" | string & =~#"^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$"# @init(prompt)
	// The network's gateway: the bridge (Incus) or router address. Travels
	// with the subnet: set both or neither. Empty means auto-assign.
	gateway: *"" | string & =~#"^([0-9]{1,3}\.){3}[0-9]{1,3}$"# @init(prompt)
	// Static addresses on the network, keyed by rendered service name.
	// Empty means auto-assign.
	static: [string]: {
		ipv4: *"" | string & =~#"^([0-9]{1,3}\.){3}[0-9]{1,3}$"# @init(prompt)
	}
	...
}

// #Static renders one attachment per answered static address, into the
// chart's services: fill `s` (the chart's values.network), read `out`, and
// embed it at the chart's root. A static without the CIDR pair renders
// nothing, so the combination fails at render time instead of at up.
#Static: {
	s: #Values
	net: *"default" | string
	out: {
		if s.subnet != "" && s.gateway != "" {
			for name, cfg in s.static {
				if cfg.ipv4 != "" {
					services: "\(name)": networks: {"\(net)": {ipv4_address: cfg.ipv4}}
				}
			}
		}
	}
}

// #Network renders one network's ipam annotation: fill `s`, read `out`.
// An empty subnet or gateway renders nothing, so a chart can wire it
// unconditionally; the pair travels together because engines require both.
#Network: {
	s: {
		subnet:  *"" | string
		gateway: *"" | string
		...
	}
	out: {
		if s.subnet != "" && s.gateway != "" {
			ipam: config: [{subnet: s.subnet, gateway: s.gateway}]
		}
	}
}

// #Attach renders one static attachment: fill `s` (the ipv4 address), read
// `out`, and place the result under the service's networks.<name>. An empty
// ipv4 renders nothing, so a chart can wire it unconditionally.
#Attach: {
	s: ipv4: *"" | string
	out: {
		if s.ipv4 != "" {
			ipv4_address: s.ipv4
		}
	}
}
