# District gangs
Talk to gang NPCs via G. Gang membership is attached to world role solo/host/guest, as are existing social relationships, not to an individual save slot. West and East each have three existing residents with stable hierarchy. Recruit at leader or authority. Real shared approaches with your teammates grant +12 reputation; winning an exercise duel against the opposing team grants +18. Empty approaches do not count. Member at 15, authority at 40, leadership at 80 plus four shared sessions and two wins. Only one player leader per faction; leaving restores NPC leadership. No changes to player stats or arena damage.
Territory scores [-100,100], West <=-20, East >=20; middle disputed. Two on two series of individual arena bouts, 2:0 shifts influence by 45, 1:1 leaves it unchanged. No street combat, no takeover of neutral sport/park zones. Four NPC training contest uses actual pushup simulation. Requests wait for eligible free NPCs. Existing arena leases and event state keep the world authoritative. Checkpoint contains membership, territory and pending contests, with server validation.

## 5×5 update (supersedes earlier series)
Five permanent NPCs per side (existing three plus two recruits). A shared courtyard brawl starts after both groups walk to their positions; next gathering due 300 seconds from actual start, with delays if participants or events are busy. Ten simultaneous skinned fighters use existing AI, physical contact, hit reactions, health, stamina and ragdoll. Opponents retarget dynamically; no friendly damage. Last team standing wins; at 90 seconds compare surviving count then health. Gang territory changes only on team result. Individual bouts never count. Checkpoint carries the 10 poses to the guest; interrupted battles are cancelled without awarding territory. Players are spectators in this version.


## Общая казна

Каждая банда имеет общий баланс, видимый всем её участникам через разговор с NPC → «Посмотреть баланс и операции». Участники не делят личные кошельки и не могут переводить друг другу деньги.

- Завершённая командная тренировка приносит 20 ₽ в казну банды, запросившей событие.
- Территориальный бой приносит в казну команды, запросившей встречу: 65 ₽ за победу, 25 ₽ за ничью, 15 ₽ за поражение.
- Эти выплаты больше не начисляются лично инициатору; личная награда за выполненное поручение банды остаётся у игрока.
- Только игрок-лидер может оплатить «Поддержку следующего боя» за 80 ₽. На одну команду одновременно действует одна поддержка.
- Если поддержанная команда выигрывает следующий территориальный бой, она получает +8 дополнительного влияния в этом районе. При ничьей или поражении поддержка расходуется без бонуса.
- Онлайн-баланс, журнал, покупки и повторные запросы обрабатывает домашний сервер. Суммы и команду клиент передать не может. Состояние сохраняется в online/data/gang_treasury.json и резервной копии .bak.
- В одиночной игре казна сохраняется в NPC checkpoint (user://park_npcs.json). Старые checkpoint автоматически получают пустую казну.
- Онлайн-операции проверяют членство и лидерство по последнему принятому сервером NPC checkpoint. Ведущий NPC-симуляции остаётся доверенной стороной, поэтому это защита от обычного клиентского подлога транзакций, а не античит против взломанного хоста.
