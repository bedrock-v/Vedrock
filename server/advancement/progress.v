module advancement

// Progress is one player's criteria and finished advancements.
pub struct Progress {
pub mut:
	met  map[string][]string
	done map[string]bool
}

pub fn (p &Progress) is_done(id string) bool {
	return p.done[id] or { false }
}

// record marks every criterion trigger fires on target and returns the
// advancements that finished because of it, parents first.
pub fn (mut p Progress) record(trigger Trigger, target string) []Advancement {
	return p.record_in(process_registry, trigger, target)
}

fn (mut p Progress) record_in(r &Registry, trigger Trigger, target string) []Advancement {
	mut finished := []Advancement{}
	for a in r.all() {
		if p.is_done(a.id) {
			continue
		}
		mut met := p.met[a.id] or { []string{} }
		for name, c in a.criteria {
			if name !in met && c.matches(trigger, target) {
				met << name
			}
		}
		if met.len > 0 {
			p.met[a.id] = met
		}
		if a.parent != '' && !p.is_done(a.parent) {
			continue
		}
		if a.satisfied_by(met) {
			p.done[a.id] = true
			p.met.delete(a.id)
			finished << a
		}
	}
	return finished
}
