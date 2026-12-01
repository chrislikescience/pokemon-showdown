/**
 * PBattler team generator for "[Gen 9] Random Everything".
 *
 * For each of the 6 team slots it picks a random generation (1-9), then a Pokemon that debuted in
 * that generation. Sets for Gen 1-7 Pokemon come from Showdown's Gen 7 Random Battle sets (they
 * include Mega Stones and Z-Crystals); sets for Gen 8-9 Pokemon come from the Gen 9 Random Battle sets.
 */
import { Dex } from '../../../sim/dex';
import type { PRNG, PRNGSeed } from '../../../sim/prng';
import { RandomTeams } from '../gen9/teams';
import RandomGen7Teams from '../gen7/teams';

const MAX_GEN = 9;
const OLD_GEN_LIMIT = 7; // Pokemon from Gen 1-7 use Gen 7 sets

export class RandomPBattlerTeams extends RandomTeams {
	constructor(format: Format | string, prng: PRNG | PRNGSeed | null) {
		super(format, prng);
	}

	override randomTeam() {
		const newGenerator = new RandomTeams(this.format, this.prng);
		let oldGenerator: RandomTeams | null = null;
		const gen7Format = Dex.formats.get('gen7randomgimmickbattle');
		if (gen7Format.exists) oldGenerator = new RandomGen7Teams(gen7Format, this.prng) as any;

		const byGen: { [gen: number]: PokemonSet[] } = {};
		const speciesGen = (set: PokemonSet) => this.dex.species.get(set.species).gen;
		const baseOf = (set: PokemonSet) => this.dex.species.get(set.species).baseSpecies;
		const addTeam = (team: PokemonSet[]) => {
			for (const set of team) {
				const gen = speciesGen(set);
				if (!gen) continue;
				(byGen[gen] ||= []).push(set);
			}
		};
		const generateFor = (gen: number) => {
			const generator = gen <= OLD_GEN_LIMIT && oldGenerator ? oldGenerator : newGenerator;
			addTeam(generator.getTeam());
		};

		const team: PokemonSet[] = [];
		const usedBases = new Set<string>();
		let attempts = 0;
		while (team.length < 6 && attempts < 80) {
			attempts++;
			const gen = this.random(1, MAX_GEN + 1);
			let candidates = (byGen[gen] || []).filter(set => !usedBases.has(baseOf(set)));
			if (!candidates.length) {
				generateFor(gen);
				candidates = (byGen[gen] || []).filter(set => !usedBases.has(baseOf(set)));
				if (!candidates.length) continue;
			}
			const set = this.sample(candidates);
			usedBases.add(baseOf(set));
			team.push(set);
		}

		// Safety net: fill any remaining slots from whatever was generated
		if (team.length < 6) {
			const leftovers = Object.values(byGen).flat().filter(set => !usedBases.has(baseOf(set)));
			while (team.length < 6 && leftovers.length) {
				const set = this.sample(leftovers);
				leftovers.splice(leftovers.indexOf(set), 1);
				if (usedBases.has(baseOf(set))) continue;
				usedBases.add(baseOf(set));
				team.push(set);
			}
		}
		return team;
	}
}

export default RandomPBattlerTeams;
