# SPDX-License-Identifier: GPL-3.0-or-later
"""Writing a food list to share, in a folder of three files:

- ``foods.jsonl``: each food as it is now, ready for someone else to drop
  into their own ``events/`` folder (the app gathers it in; see "Files
  and folders" in ``docs/data-format.md``);
- ``foods.csv``: the same foods as a plain table, one row per food, one
  column per nutrient (per 100 g or 100 ml), for any other tool;
- ``datapackage.json``: a Frictionless Data Package (an open standard)
  describing every column of ``foods.csv``: its type, its unit as a UCUM
  code, and the nutrient's INFOODS tagname and USDA FoodData Central
  numbers. Tools in Python, R and others validate and load it directly.

Each food becomes one ``food_created`` event with its current name,
unit, label values, serving and ingredients. Its id stays the food's own,
so sharing the same list twice adds nothing twice. Nothing else of the
person who shares it is written: no device name or id (a fixed "shared
food list" device stands in), no times the foods were made or changed
(each event is dated when the file is written), and no deleted foods.
"""

import json
from datetime import datetime, timezone
from pathlib import Path

from .export import export
from .food import foods
from .things import collect_things

#: The device that stands in for the person sharing: a fixed id, so a
#: shared list never looks like one of the reader's own devices.
SHARED_DEVICE_ID = "01900000-0000-7000-8000-0000005ea4ed"

#: Its name, shown in Settings under Devices.
SHARED_DEVICE_NAME = "Shared food list"

#: The fields of a food that are shared: what it is, never who made it.
_FOOD_FIELDS = ("name", "measured_in", "nutrients_per_100", "serving", "ingredients")


def shared_food_lines(events, now=None):
    """The lines of a shared ``foods.jsonl``: one ``food_created`` event
    per food that is not deleted, sorted by name, as JSON text."""
    moment = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
    recorded_at = moment.strftime("%Y-%m-%dT%H:%M:%S.") + f"{moment.microsecond // 1000:03d}+00:00"
    foods = [food for food in collect_things(events, "food", "food_created", "food") if not food["deleted"]]
    foods.sort(key=lambda food: str(food.get("name", "")).lower())
    lines = []
    for food in foods:
        data = {field: food[field] for field in _FOOD_FIELDS if food.get(field) is not None}
        event = {
            "format_version": 1,
            "id": food["id"],
            "recorded_at": recorded_at,
            "device_id": SHARED_DEVICE_ID,
            "device_name": SHARED_DEVICE_NAME,
            "module": "food",
            "type": "food_created",
            "data": data,
        }
        lines.append(json.dumps(event, ensure_ascii=False, separators=(",", ":")))
    return lines


#: What ``datapackage.json`` says about the shared list.
_ABOUT = {
    "name": "ippo-shared-foods",
    "title": "Foods with label values, collected by hand",
    "description": (
        "Foods with their nutrition label values per 100 g or 100 ml, as one person logged "
        "them in the Ippo app while tracking what they ate: read from packaging, restaurant "
        "information or estimates (an estimate says so in its name). Collected for personal "
        "use, not checked against a reference: values may be wrong. Each field gives its "
        "type and meaning; 'unit' is a UCUM code (https://ucum.org) and 'codes' gives the "
        "nutrient's INFOODS tagname and USDA FoodData Central numbers. An empty cell means "
        "the label did not give it, never zero."
    ),
    "licenses": [
        {
            "name": "CC0-1.0",
            "path": "https://creativecommons.org/publicdomain/zero/1.0/",
            "title": "CC0 1.0 Universal: no rights reserved",
        }
    ],
}


def write_shared_foods(events, folder, now=None):
    """Writes the shared food list of ``events`` into ``folder`` (see the
    module's description). Returns how many foods it holds."""
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    lines = shared_food_lines(events, now=now)
    with open(folder / "foods.jsonl", "w", encoding="utf-8", newline="\n") as out:
        for line in lines:
            out.write(line + "\n")
    table = foods(events)
    table = table[~table["deleted"]].drop(columns=["deleted", "recorded_utc"])
    table = table.sort_values("name", key=lambda names: names.str.lower())
    export({"foods": table.reset_index(drop=True)}, folder, parquet=False, about=_ABOUT, readme=False)
    # The codebook repeats datapackage.json for people; the package is
    # the standard, so only it is kept beside the data.
    (folder / "codebook.csv").unlink()
    return len(lines)
