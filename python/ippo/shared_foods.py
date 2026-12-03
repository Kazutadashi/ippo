# SPDX-License-Identifier: GPL-3.0-or-later
"""Writing a food list to share, in a folder of two files:

- ``foods.csv``: one row per food, one column per nutrient (per 100 g or
  100 ml), in the columns of the app's own food list
  (``tables/foods.csv``). Anyone can open it in any tool; an Ippo user
  can copy it into their data folder's ``tables/`` folder (under another
  name starting with ``foods``, such as ``foods-shared.csv``) and the
  app gathers the foods into their list.
- ``datapackage.json``: a Frictionless Data Package (an open standard)
  describing every column of ``foods.csv``: its type, its unit as a UCUM
  code, and the nutrient's INFOODS tagname and USDA FoodData Central
  numbers. Tools in Python, R and others validate and load it directly.

Each food keeps its own id, so sharing the same list twice adds nothing
twice. Nothing else of the person who shares it is written: no device
name or id, no times the foods were made or changed, and no deleted
foods.
"""

from pathlib import Path

from .export import export
from .food import foods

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


def shared_foods_table(events, food_table=()):
    """The foods to share: every food that is not deleted, by name, with
    the columns of ``foods.csv`` and none about who made them or when."""
    table = foods(events, food_table)
    table = table[~table["deleted"]].drop(columns=["deleted", "recorded_utc"])
    table = table.sort_values("name", key=lambda names: names.str.lower())
    return table.reset_index(drop=True)


def write_shared_foods(events, folder, food_table=()):
    """Writes the shared food list into ``folder`` (see the module's
    description). Returns how many foods it holds."""
    folder = Path(folder)
    table = shared_foods_table(events, food_table)
    export({"foods": table}, folder, parquet=False, about=_ABOUT, readme=False)
    # The codebook repeats datapackage.json for people; the package is
    # the standard, so only it is kept beside the data.
    (folder / "codebook.csv").unlink()
    return len(table)
