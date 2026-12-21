# Генератор игровых данных GuildCrown

Собирает `data/*.lua` из таблиц клиента WoW Forever. Источник — выгрузка DB2 в CSV на wago.tools
(продукт `wowf`, локаль ruRU). В релиз аддона не попадает (`.pkgmeta` исключает `dev/`).

    python3 dev/datagen/build.py                 # последняя сборка wowf
    python3 dev/datagen/build.py 1.60.1.71542    # конкретная сборка
    python3 dev/datagen/build.py --check         # только проверка, ничего не пишет
    python3 dev/datagen/test_gcdata.py           # тесты генератора

## Что откуда

- `Enchants.lua`: чарки, которые можно получить в Forever. Источники — рецепты «Наложения чар»
  (SkillLineAbility, навык 333) и предметы, видимые в клиенте (есть строка в ItemSparse).
  Связь «чарка → заклинание → слот»: SpellEffect (эффекты 53/54) и SpellEquippedItems.
- `Consumables.lua`: зелья, эликсиры, настойки, свитки и еда (Item, класс 0, подклассы 1–5).
  Баф — заклинание предмета плюс то, что оно запускает (например, «Сытость» после еды).
- `Buffs.lua`: названия бафов. `Raids.lua`: рейдовые карты (Map) и боссы (DungeonEncounter).
- `Profiles.lua`: рекомендации. Пишутся вручную в `profiles.json` и `live.json`, генератор
  проверяет каждый ID по таблицам клиента.

Типы ID не смешиваются: itemID, spellID, enchantID, encounterID, mapID.
Если данные не изменились, файл не перезаписывается (дата тоже остаётся прежней).
Лут боссов в клиенте не хранится: аддон запоминает его сам в реальных рейдах.
