# SPDX-License-Identifier: GPL-3.0-or-later
"""Tables for the exercise module ("Module: exercise" in the data format)."""

import pandas as pd

from .things import as_dates, collect_things, table


def exercises(events):
    """One row per exercise, including deleted ones.

    Columns: ``exercise_id``, ``name``, ``measured_in`` (``"reps"`` or
    ``"seconds"``), ``description``, ``archived``, ``deleted``,
    ``recorded_utc``.
    """
    rows = collect_things(events, "exercise", "exercise_created", "exercise")
    for row in rows:
        row["archived"] = row.get("archived") is True
    result = table(
        rows, ["id", "name", "measured_in", "description", "archived", "deleted", "recorded_utc"]
    ).rename(columns={"id": "exercise_id"})
    result["archived"] = result["archived"].astype(bool)
    return result


def sets(events):
    """One row per set. Deleted sets, and sets of deleted exercises, are
    left out, as in the app.

    In the files, a set stores ``reps`` or ``seconds``: its own unit,
    which stays right even if the exercise's unit was changed later.
    Here both become ``value``, with the unit in ``unit``, so every
    exercise fits in one column.

    Columns: ``set_id``, ``date``, ``exercise_id``, ``exercise`` (its
    current name), ``set_number``, ``value``, ``unit``, ``time`` (when it
    was done on the local clock, ``HH:MM``: as typed in, else when it was
    logged), ``weight_kg``, ``reps_in_reserve``, ``note``,
    ``recorded_utc``.
    """
    definitions = exercises(events)
    live = definitions[~definitions["deleted"]].set_index("exercise_id")

    rows = []
    for item in collect_things(events, "exercise", "set_recorded", "set"):
        exercise_id = item.get("exercise_id")
        if item["deleted"] or exercise_id not in live.index:
            continue
        rows.append({
            "set_id": item["id"],
            "date": item.get("date"),
            "exercise_id": exercise_id,
            "exercise": live.at[exercise_id, "name"],
            "set_number": item.get("set_number"),
            "value": item.get("reps", item.get("seconds")),
            "unit": _unit_of(item),
            "time": item.get("time") or _clock(item.get("recorded_local")),
            "weight_kg": item.get("weight_kg"),
            "reps_in_reserve": item.get("reps_in_reserve"),
            "note": item.get("note"),
            "recorded_utc": item["recorded_utc"],
        })
    columns = ["set_id", "date", "exercise_id", "exercise", "set_number", "value",
               "unit", "time", "weight_kg", "reps_in_reserve", "note", "recorded_utc"]
    result = table(rows, columns)
    result["date"] = as_dates(result["date"])
    result["value"] = pd.to_numeric(result["value"], errors="coerce")
    result = result.dropna(subset=["date", "value"])
    return result.sort_values(["date", "recorded_utc"]).reset_index(drop=True)


def exercise_days(events):
    """One row per exercise per day it was done.

    Columns: ``date``, ``exercise_id``, ``exercise``, ``unit``, ``sets``
    (how many), ``total`` (all reps or seconds added up), ``best`` (the
    best single set). ``best`` is usually the clearest sign of progress.
    """
    grouped = sets(events).groupby(["date", "exercise_id", "exercise", "unit"])
    result = grouped["value"].agg(sets="count", total="sum", best="max")
    return result.reset_index()


def _clock(moment):
    """``HH:MM`` of a local timestamp, or None without one."""
    return None if moment is None or pd.isna(moment) else moment.strftime("%H:%M")


def _unit_of(data):
    """The unit a set or goal was saved in: ``"reps"`` if it has a
    ``reps`` field, else ``"seconds"``."""
    return "reps" if data.get("reps") is not None else "seconds"


#: The days of the week, as ISO 8601 numbers them (1 is Monday).
WEEKDAYS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]


def exercise_goals(events):
    """One row per goal recorded, in the order recorded. Goals of deleted
    exercises are left out, as in the app.

    A goal applies from ``date`` on, until the next goal of the same
    exercise; of two with the same ``date``, the one recorded last. So
    the goal on a day is the last row of its exercise with ``date`` on or
    before that day (``pandas.merge_asof`` does this).

    Columns: ``date`` (the first day it applies to), ``exercise_id``,
    ``exercise`` (its current name), ``monday`` to ``sunday`` (whether it
    is planned for that day of the week), ``sets``, ``value`` (reps or
    seconds of each set), ``unit`` (the goal's own), ``recorded_utc``. A
    row with ``sets`` empty means the goal was removed. A goal with no
    day planned still says how much a session is.
    """
    definitions = exercises(events)
    live = definitions[~definitions["deleted"]].set_index("exercise_id")
    of_exercise = events[(events["module"] == "exercise") & (events["type"] == "goal_recorded")]

    rows = []
    for event in of_exercise.itertuples(index=False):
        exercise_id = event.data.get("exercise_id")
        if exercise_id not in live.index:
            continue
        days = event.data.get("days")
        if event.data.get("sets") is None:
            # The goal was removed from this day on.
            planned, number_of_sets, value, unit = set(), None, None, None
        else:
            # Missing or empty days: a goal planned on no particular day.
            planned = set(days) if isinstance(days, list) else set()
            number_of_sets = event.data.get("sets")
            value = event.data.get("reps", event.data.get("seconds"))
            unit = _unit_of(event.data)
        row = {
            "date": event.data.get("date"),
            "exercise_id": exercise_id,
            "exercise": live.at[exercise_id, "name"],
            "sets": number_of_sets,
            "value": value,
            "unit": unit,
            "recorded_utc": event.recorded_utc,
        }
        for number, name in enumerate(WEEKDAYS, start=1):
            row[name] = number in planned
        rows.append(row)
    columns = ["date", "exercise_id", "exercise", *WEEKDAYS, "sets", "value", "unit",
               "recorded_utc"]
    result = table(rows, columns)
    result["date"] = as_dates(result["date"])
    for column in ("sets", "value"):
        result[column] = pd.to_numeric(result[column], errors="coerce")
    for name in WEEKDAYS:
        result[name] = result[name].astype(bool)
    return result.dropna(subset=["date"]).reset_index(drop=True)


def steps(events):
    """One row per day with steps logged. If two counts were recorded for
    the same day (from two devices), the one recorded last counts, as in
    the app; deleted counts are left out.

    Columns: ``date``, ``steps``, ``recorded_utc``.
    """
    rows = [
        {"date": item.get("date"), "steps": item.get("steps"), "recorded_utc": item["recorded_utc"]}
        for item in collect_things(events, "exercise", "steps_recorded", "steps")
        if not item["deleted"]
    ]
    result = table(rows, ["date", "steps", "recorded_utc"])
    result["date"] = as_dates(result["date"])
    result["steps"] = pd.to_numeric(result["steps"], errors="coerce")
    result = result.dropna(subset=["date", "steps"]).sort_values(["date", "recorded_utc"])
    result = result.drop_duplicates("date", keep="last")
    result["steps"] = result["steps"].astype(int)
    return result.reset_index(drop=True)
