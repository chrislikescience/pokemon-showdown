// PBattler custom formats (merged into the main list by Pokemon Showdown)

const GIMMICK_LABELS: { [k: string]: string } = {
	mega: 'Mega Evolution',
	zmove: 'Z-Moves',
	dynamax: 'Dynamax',
	tera: 'Terastallization',
};

/** Picks one gimmick for the whole battle and makes sure both players can (only) use that one. */
function applyRandomGimmick(battle: any, gimmicks: string[]) {
	const gimmick: string = battle.sample(gimmicks);
	battle.add('-message', `This battle's gimmick is ${GIMMICK_LABELS[gimmick]}!`);

	const giveItem = (pokemon: any, itemName: string) => {
		const item = battle.dex.items.get(itemName);
		pokemon.item = item.id;
		pokemon.itemState = typeof battle.initEffectState === 'function' ?
			battle.initEffectState({ id: item.id, target: pokemon }) : { id: item.id, target: pokemon };
	};

	for (const side of battle.sides) {
		// Dynamax is normally Gen 8 only; switch it on (or keep it off) for this battle
		side.dynamaxUsed = gimmick !== 'dynamax';
		if (gimmick === 'dynamax') {
			// the engine's own check refuses Dynamax outside Gen 8, so allow it here
			side.canDynamaxNow = function () {
				if (battle.gameType === 'multi' && battle.turn % 2 !== [1, 1, 0, 0][this.n]) return false;
				return !this.dynamaxUsed;
			};
		}
		// Z-Moves are only usable when Z-Moves is the gimmick
		if (gimmick !== 'zmove') side.zMoveUsed = true;

		// Swap out Mega Stones / Z-Crystals that don't match this battle's gimmick
		let hasGimmickItem = false;
		for (const pokemon of side.pokemon) {
			const item = pokemon.getItem();
			if (!item.megaStone && !item.zMove) continue;
			const keep = (gimmick === 'mega' && item.megaStone) || (gimmick === 'zmove' && item.zMove);
			if (keep) {
				hasGimmickItem = true;
			} else {
				giveItem(pokemon, 'Life Orb');
			}
		}

		// Make sure every team can actually use the chosen gimmick
		if (gimmick === 'mega' && !hasGimmickItem) {
			for (const pokemon of side.pokemon) {
				const megaForme = (pokemon.baseSpecies.otherFormes || [])
					.map((f: string) => battle.dex.species.get(f))
					.find((s: any) => s.isMega && s.requiredItem);
				if (megaForme) {
					giveItem(pokemon, megaForme.requiredItem);
					break;
				}
			}
		}
		if (gimmick === 'zmove' && !hasGimmickItem) {
			for (const pokemon of side.pokemon) {
				const move = pokemon.baseMoves
					.map((id: string) => battle.dex.moves.get(id))
					.find((m: any) => m.category !== 'Status' && m.type !== '???' && m.type !== 'Stellar');
				if (!move) continue;
				const crystal = battle.dex.items.all().find((i: any) => i.zMoveType === move.type && !i.itemUser);
				if (crystal) {
					giveItem(pokemon, crystal.name);
					break;
				}
			}
		}

		// Recalculate what each Pokemon is allowed to do
		for (const pokemon of side.pokemon) {
			pokemon.canMegaEvo = gimmick === 'mega' ? battle.actions.canMegaEvo(pokemon) : null;
			pokemon.canUltraBurst = gimmick === 'zmove' ? battle.actions.canUltraBurst(pokemon) : null;
			if ('canTerastallize' in pokemon) {
				pokemon.canTerastallize = gimmick === 'tera' && battle.actions.canTerastallize ?
					battle.actions.canTerastallize(pokemon) : null;
			}
		}
	}
}

export const Formats: import('../sim/dex-formats').FormatList = [
	{
		section: "PBattler",
	},
	{
		name: "[Gen 9] Random Everything",
		desc: `Every Pok&eacute;mon on your team comes from a random generation (1-9), and each battle randomly ` +
			`picks ONE gimmick for both players: Mega Evolution, Z-Moves, Dynamax, or Terastallization.`,
		mod: 'pbattler',
		team: 'random',
		ruleset: ['Obtainable', 'Species Clause', 'HP Percentage Mod', 'Cancel Mod', 'Sleep Clause Mod', 'Illusion Level Mod'],
		onBegin() {
			applyRandomGimmick(this, ['mega', 'zmove', 'dynamax', 'tera']);
		},
	},
	{
		name: "[Gen 7] Random Gimmick Battle",
		desc: `Random teams with Pok&eacute;mon from Gens 1-7. Each battle randomly picks ONE gimmick for both players: ` +
			`Mega Evolution, Z-Moves, or Dynamax.`,
		mod: 'gen7',
		team: 'random',
		ruleset: ['Obtainable', 'Sleep Clause Mod', 'HP Percentage Mod', 'Cancel Mod', 'Illusion Level Mod'],
		onBegin() {
			applyRandomGimmick(this, ['mega', 'zmove', 'dynamax']);
		},
	},
];
