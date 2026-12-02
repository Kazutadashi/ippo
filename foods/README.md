# Foods with label values, collected by hand

30 foods with their nutrition label values, per 100 g or 100 ml, as I
logged them in Ippo while tracking what I ate: read from packaging,
from restaurant nutrition information, or estimated (an estimate says
so in its name). **This is real data collected in the wild, for my own
use. It has not been checked against any reference, and some values
may be wrong.** Check anything that matters against the label.

## The files

| File | What it is | Use it with |
| --- | --- | --- |
| `foods.csv` | One row per food, one column per nutrient (per 100 g or 100 ml, see `measured_in`), plus serving size and ingredients. An empty cell means the label did not give it, never zero. | Any spreadsheet or analysis tool |
| `datapackage.json` | A [Frictionless Data Package](https://datapackage.org): every column's type and meaning, its unit as a [UCUM](https://ucum.org) code, and each nutrient's [INFOODS](https://www.fao.org/infoods/infoods/standards-guidelines/food-component-identifiers-tagnames/en/) tagname and [USDA FoodData Central](https://fdc.nal.usda.gov) nutrient id and number. | Frictionless tools (Python, R, …) load and validate it directly |
| `foods.jsonl` | The same foods as Ippo events (`food_created`, see `docs/data-format.md`). | Ippo: copy it into your data folder's `events/` folder and the app adds the foods to your list. Adding it twice adds nothing twice. |

Each food has a stable id (a UUIDv7) in all three files, so the files
can be matched to each other and to later versions of this list.

Made with `python -m ippo share-foods`, which writes the foods as they
are now, without device names, ids or the times they were logged.

## License

[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/): no
rights reserved. Use it for anything, no credit needed. (The rest of
this repository, the app's code, is under the GPL; see `LICENSE`.)
