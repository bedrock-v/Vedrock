module protover

import bedrock_v.protocol
import bedrock_v.protocol.enums

// Version is one protocol the server can speak to a client.
pub struct Version {
pub:
	id                int
	minecraft_version string
}

pub const native = Version{
	id:                int(protocol.protocol_id)
	minecraft_version: protocol.minecraft_version
}

// known lists every version this build has a codec for. The protocol library
// ships one packet set, so it only holds the native one until the library can
// hand out a pool per version.
const known = [native]

// Set is the versions a server accepts, oldest first.
pub struct Set {
pub:
	versions []Version
}

// new_set picks the accepted versions out of the known ones. No ids means the
// native version alone.
pub fn new_set(ids []int) !Set {
	if ids.len == 0 {
		return Set{
			versions: [native]
		}
	}
	mut versions := []Version{}
	for id in ids {
		v := find_known(id) or {
			return error('protocol ${id} is not supported by this build, known: ${known.map(it.id)}')
		}
		if versions.any(it.id == id) {
			continue
		}
		versions << v
	}
	versions.sort(a.id < b.id)
	return Set{
		versions: versions
	}
}

fn find_known(id int) ?Version {
	for v in known {
		if v.id == id {
			return v
		}
	}
	return none
}

pub fn (s Set) resolve(id int) ?Version {
	for v in s.versions {
		if v.id == id {
			return v
		}
	}
	return none
}

// newest is the version advertised to clients that have not connected yet.
pub fn (s Set) newest() Version {
	return s.versions.last()
}

// reject_status is the play status for a client on a version outside the set.
// A client between two accepted versions is told the server is out of date.
pub fn (s Set) reject_status(id int) enums.PlayStatus {
	if id < s.versions[0].id {
		return .login_failed_client_old
	}
	return .login_failed_server_old
}

// describe names the accepted game versions for a rejection message.
pub fn (s Set) describe() string {
	if s.versions.len == 1 {
		return s.versions[0].minecraft_version
	}
	return '${s.versions[0].minecraft_version} to ${s.newest().minecraft_version}'
}
