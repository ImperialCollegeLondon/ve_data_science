"""Tests for the functional group population density functions."""

import pandas as pd
import pytest
from ve_data_tools.fg_population_density import (
    calculate_fg_population_density,
    plot_fg_population_density,
)


def test_calculate_landscape_population_density():
    """Calculate density using the full simulation area."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0, 0],
            "functional_group": ["herbivore", "herbivore"],
            "individuals": [40, 60],
            "centroid_key": [0, 1],
        }
    )

    result = calculate_fg_population_density(
        cohort_df=cohort_df,
        cell_size=100,
        n_cells_x=2,
        n_cells_y=2,
        density_unit="km2",
        density_scope="landscape",
    )

    assert result.loc[0, "total_individuals"] == 100
    assert result.loc[0, "area_m2"] == 40_000
    assert result.loc[0, "population_density"] == pytest.approx(2_500)


def test_calculate_territory_population_density():
    """Calculate density from unique occupied territory cells."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0, 0],
            "functional_group": ["herbivore", "herbivore"],
            "individuals": [40, 60],
            "centroid_key": [0, 1],
            "territory": ["[0, 1]", "[1, 2]"],
        }
    )

    result = calculate_fg_population_density(
        cohort_df=cohort_df,
        cell_size=100,
        n_cells_x=2,
        n_cells_y=2,
        density_unit="km2",
        density_scope="territory",
    )

    assert result.loc[0, "territory_cells"] == 3
    assert result.loc[0, "area_m2"] == 30_000
    assert result.loc[0, "population_density"] == pytest.approx(100 / 0.03)


def test_calculate_cell_population_density():
    """Calculate density per grid cell, with zeros for empty cells."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0, 0],
            "functional_group": ["herbivore", "herbivore"],
            "individuals": [40, 60],
            "centroid_key": [0, 1],
            "territory": ["[0, 1]", "[1, 2]"],
        }
    )

    result = calculate_fg_population_density(
        cohort_df=cohort_df,
        cell_size=100,
        n_cells_x=2,
        n_cells_y=2,
        density_unit="km2",
        density_scope="cell",
    )

    densities = result.set_index("cell_id")["population_density"].to_dict()
    assert densities == pytest.approx({0: 2_000, 1: 5_000, 2: 3_000, 3: 0})
    assert set(result["area_m2"]) == {10_000}


def test_calculate_cell_population_density_matches_landscape_total():
    """Check that cell individuals add up to the landscape total."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0, 0, 1],
            "functional_group": ["herbivore", "carnivore", "herbivore"],
            "individuals": [40, 10, 1],
            "centroid_key": [0, 3, 0],
            "territory": ["[0, 1]", "[3]", "[0, 1, 2, 3]"],
        }
    )
    settings = {"cell_size": 100, "n_cells_x": 2, "n_cells_y": 2}

    cell = calculate_fg_population_density(
        cohort_df=cohort_df, density_scope="cell", **settings
    )
    landscape = calculate_fg_population_density(
        cohort_df=cohort_df, density_scope="landscape", **settings
    )

    cell_totals = cell.groupby(["time_index", "functional_group"])[
        "total_individuals"
    ].sum()
    landscape_totals = landscape.set_index(["time_index", "functional_group"])[
        "total_individuals"
    ]
    assert cell_totals[landscape_totals.index].tolist() == pytest.approx(
        landscape_totals.tolist()
    )

    # 2 time steps x 2 functional groups x 4 cells, zeros included
    assert len(cell) == 16
    assert cell_totals.loc[(1, "carnivore")] == 0


@pytest.mark.parametrize("territory", ["[0, 4]", "[-1, 0]"])
def test_calculate_cell_population_density_cell_outside_grid(territory):
    """Check that territory cells outside the grid raise an error."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0],
            "functional_group": ["herbivore"],
            "individuals": [10],
            "centroid_key": [0],
            "territory": [territory],
        }
    )

    with pytest.raises(ValueError, match="outside the grid"):
        calculate_fg_population_density(
            cohort_df=cohort_df,
            cell_size=100,
            n_cells_x=2,
            n_cells_y=2,
            density_scope="cell",
        )


def test_plot_fg_population_density_cell_scope():
    """Check that plotting the cell scope raises an error."""
    density_df = pd.DataFrame(
        {
            "time_index": [0],
            "functional_group": ["herbivore"],
            "population_density": [1.0],
        }
    )

    with pytest.raises(ValueError, match="not supported"):
        plot_fg_population_density(density_df, density_scope="cell")
