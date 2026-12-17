"""Tests for shared animal population utilities."""

import pandas as pd
import pytest
from ve_data_tools.animal_population_utils import (
    allocate_to_territory_cells,
    check_grid_dimensions,
    check_required_columns,
    get_area_conversion,
    get_unit_label,
    parse_territory_cells,
)


def test_check_required_columns():
    """Check that missing required columns raise an error."""
    dataframe = pd.DataFrame({"a": [1], "b": [2]})
    assert check_required_columns(dataframe, {"a", "b"}) is None

    with pytest.raises(ValueError, match=r"missing.*required columns: c"):
        check_required_columns(dataframe, {"a", "c"})


def test_check_required_columns_empty_dataframe():
    """Check required columns in a dataframe with no rows."""
    dataframe = pd.DataFrame(columns=["a", "b"])

    assert check_required_columns(dataframe, {"a", "b"}) is None

    with pytest.raises(ValueError, match=r"missing.*required columns: c"):
        check_required_columns(dataframe, {"a", "c"})


@pytest.mark.parametrize(
    ("unit", "expected"),
    [("m2", 1.0), ("ha", 10_000.0), ("km2", 1_000_000.0)],
)
def test_get_area_conversion(unit, expected):
    """Check that the correct area conversion factor is returned for each unit."""
    assert get_area_conversion(unit) == expected


def test_get_area_conversion_invalid():
    """Check that an invalid area unit raises an error."""
    with pytest.raises(ValueError, match="density_unit must be one of"):
        get_area_conversion("acres")


@pytest.mark.parametrize(
    ("unit", "expected"),
    [("m2", "m²"), ("ha", "ha"), ("km2", "km²")],
)
def test_get_unit_label(unit, expected):
    """Check that the correct unit label is returned for each unit."""
    assert get_unit_label(unit) == expected


def test_get_unit_label_invalid():
    """Check that an invalid unit label raises an error."""
    with pytest.raises(ValueError, match="density_unit must be one of"):
        get_unit_label("acres")


def test_check_grid_dimensions():
    """Check that the grid dimensions are correctly validated."""
    dataframe = pd.DataFrame({"centroid_key": [0, 1, 1, 2]})

    # 3 cells < 4 available: fewer cells used than exist
    assert check_grid_dimensions(dataframe, 2, 2) is None
    # 3 cells == 3 available: every cell used (boundary case)
    assert check_grid_dimensions(dataframe, 1, 3) is None

    # 3 cells > 2 available: more cells than the grid allows
    with pytest.raises(ValueError, match="3 unique"):
        check_grid_dimensions(dataframe, 1, 2)


def test_check_grid_dimensions_missing_column():
    """Check that a missing grid-cell column is handled gracefully."""
    dataframe = pd.DataFrame({"other_column": [0, 1, 2]})
    assert check_grid_dimensions(dataframe, 1, 1) is None


def test_check_grid_dimensions_custom_column():
    """Check that a custom grid-cell column is correctly validated."""
    dataframe = pd.DataFrame({"cell_id": [0, 1]})

    assert check_grid_dimensions(dataframe, 1, 2, grid_cell_column="cell_id") is None

    with pytest.raises(ValueError, match="'cell_id'"):
        check_grid_dimensions(dataframe, 1, 1, grid_cell_column="cell_id")


def test_check_grid_dimensions_empty_column():
    """Check that an empty grid-cell column is accepted."""
    dataframe = pd.DataFrame({"centroid_key": []})

    assert check_grid_dimensions(dataframe, 1, 2) is None


def test_check_grid_dimensions_zero_dimensions():
    """Check that a zero-sized grid cannot contain observed cells."""
    dataframe = pd.DataFrame({"centroid_key": [0, 1]})

    with pytest.raises(ValueError, match="2 unique"):
        check_grid_dimensions(dataframe, 0, 2)


def test_check_grid_dimensions_zero_dimensions_empty_data():
    """Check the current behaviour for zero dimensions with no observed cells."""
    dataframe = pd.DataFrame({"centroid_key": []})

    assert check_grid_dimensions(dataframe, 0, 2) is None


@pytest.mark.parametrize(
    "value",
    ["[1, 2, 2, 3]", [1, 2, 2, 3]],
)
def test_parse_territory_cells(value):
    """Check that territory cells are correctly parsed into a set."""
    assert parse_territory_cells(value) == {1, 2, 3}


def test_parse_territory_cells_invalid_string():
    """Check that an invalid string raises a ValueError."""
    with pytest.raises(ValueError, match="could not be interpreted as a list"):
        parse_territory_cells("not a list")


def test_parse_territory_cells_wrong_type():
    """Check that a non-list type raises a TypeError."""
    with pytest.raises(TypeError, match="Territory values must be lists"):
        parse_territory_cells(123)

    with pytest.raises(TypeError, match="Territory values must be lists"):
        parse_territory_cells("(1, 2)")


def test_allocate_to_territory_cells():
    """Check that cohort values are split evenly across territory cells."""
    dataframe = pd.DataFrame(
        {"individuals": [40, 60], "territory": ["[0, 1]", "[1, 2]"]}
    )

    result = allocate_to_territory_cells(dataframe, "individuals")

    assert sorted(zip(result["cell_id"], result["allocated_value"])) == [
        (0, 20),
        (1, 20),
        (1, 30),
        (2, 30),
    ]
    assert set(result["n_territory_cells"]) == {2}

    cell_totals = result.groupby("cell_id")["allocated_value"].sum()
    assert cell_totals.to_dict() == {0: 20, 1: 50, 2: 30}


def test_allocate_to_territory_cells_conserves_total():
    """Check that allocation preserves the total value across cells."""
    dataframe = pd.DataFrame(
        {"individuals": [40, 60, 10], "territory": ["[0, 1]", "[1, 2]", [3]]}
    )

    result = allocate_to_territory_cells(dataframe, "individuals")

    assert result["allocated_value"].sum() == pytest.approx(110)


def test_allocate_to_territory_cells_fractional():
    """Check that fewer individuals than cells gives fractional values."""
    dataframe = pd.DataFrame({"individuals": [1], "territory": ["[0, 1, 2, 3]"]})

    result = allocate_to_territory_cells(dataframe, "individuals")

    assert set(result["cell_id"]) == {0, 1, 2, 3}
    assert result["allocated_value"].tolist() == pytest.approx([0.25] * 4)


def test_allocate_to_territory_cells_zero_value():
    """Check that a zero value is allocated as zero to every territory cell."""
    dataframe = pd.DataFrame({"individuals": [0], "territory": ["[0, 1]"]})

    result = allocate_to_territory_cells(dataframe, "individuals")

    assert set(result["cell_id"]) == {0, 1}
    assert result["allocated_value"].tolist() == [0, 0]


def test_allocate_to_territory_cells_clipped_territory():
    """Check that clipped territories use the cells held, not the target size."""
    dataframe = pd.DataFrame(
        {
            "individuals": [10],
            "territory": ["[0, 1, 2, 3]"],
            "occupancy_proportion": [1 / 50_095],
        }
    )

    result = allocate_to_territory_cells(dataframe, "individuals")

    # 10 / 4 cells held, not 10 * occupancy_proportion
    assert result["allocated_value"].tolist() == pytest.approx([2.5] * 4)


def test_allocate_to_territory_cells_empty_territory():
    """Check that an empty territory raises an error."""
    dataframe = pd.DataFrame({"individuals": [10], "territory": ["[]"]})

    with pytest.raises(ValueError, match="empty territory"):
        allocate_to_territory_cells(dataframe, "individuals")


@pytest.mark.parametrize(
    ("value", "message"),
    [(None, "missing values"), (-1, "negative values")],
)
def test_allocate_to_territory_cells_invalid_values(value, message):
    """Check that missing or negative values raise an error."""
    dataframe = pd.DataFrame({"individuals": [value], "territory": ["[0]"]})

    with pytest.raises(ValueError, match=message):
        allocate_to_territory_cells(dataframe, "individuals")


@pytest.mark.parametrize(
    ("columns", "missing_column"),
    [
        ({"individuals": [10]}, "territory"),
        ({"territory": ["[0]"]}, "individuals"),
    ],
)
def test_allocate_to_territory_cells_missing_column(columns, missing_column):
    """Check that a missing value or territory column raises an error."""
    dataframe = pd.DataFrame(columns)

    with pytest.raises(ValueError, match=f"required columns: {missing_column}"):
        allocate_to_territory_cells(dataframe, "individuals")
        
