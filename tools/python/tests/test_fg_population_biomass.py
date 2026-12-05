"""Tests for the functional group population biomass functions."""

import pandas as pd
import pytest
from ve_data_tools.fg_population_biomass import (
    calculate_fg_population_biomass,
)


def test_calculate_landscape_population_biomass():
    """Calculate biomass density using the full simulation area."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0, 0],
            "functional_group": ["herbivore", "herbivore"],
            "individuals": [40, 60],
            "mass_carbon": [0.5, 1.0],
            "mass_nitrogen": [0.3, 0.6],
            "mass_phosphorus": [0.2, 0.4],
            "centroid_key": [0, 1],
        }
    )

    result = calculate_fg_population_biomass(
        cohort_df=cohort_df,
        cell_size=100,
        n_cells_x=2,
        n_cells_y=2,
        density_unit="km2",
        density_scope="landscape",
    )

    # 40 * 1.0 kg + 60 * 2.0 kg = 160 kg over 0.04 km2
    assert result.loc[0, "total_biomass"] == pytest.approx(160)
    assert result.loc[0, "area_m2"] == 40_000
    assert result.loc[0, "biomass_density"] == pytest.approx(4_000)


def test_calculate_territory_population_biomass():
    """Calculate biomass density from unique occupied territory cells."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0, 0],
            "functional_group": ["herbivore", "herbivore"],
            "individuals": [40, 60],
            "mass_carbon": [0.5, 1.0],
            "mass_nitrogen": [0.3, 0.6],
            "mass_phosphorus": [0.2, 0.4],
            "centroid_key": [0, 1],
            "territory": ["[0, 1]", "[1, 2]"],
        }
    )

    result = calculate_fg_population_biomass(
        cohort_df=cohort_df,
        cell_size=100,
        n_cells_x=2,
        n_cells_y=2,
        density_unit="km2",
        density_scope="territory",
    )

    assert result.loc[0, "territory_cells"] == 3
    assert result.loc[0, "area_m2"] == 30_000
    assert result.loc[0, "biomass_density"] == pytest.approx(160 / 0.03)


def test_landscape_biomass_from_total_area():
    """Use total_area_m2 instead of grid settings."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0],
            "functional_group": ["herbivore"],
            "individuals": [10],
            "mass_carbon": [0.5],
            "mass_nitrogen": [0.3],
            "mass_phosphorus": [0.2],
        }
    )

    result = calculate_fg_population_biomass(
        cohort_df=cohort_df,
        total_area_m2=1_000_000,
    )

    assert result.loc[0, "biomass_density"] == pytest.approx(10)


def test_territory_biomass_requires_cell_size():
    """Raise a clear error when territory density has no cell size."""
    cohort_df = pd.DataFrame(
        {
            "time_index": [0],
            "functional_group": ["herbivore"],
            "individuals": [10],
            "mass_carbon": [0.5],
            "mass_nitrogen": [0.3],
            "mass_phosphorus": [0.2],
            "territory": ["[0]"],
        }
    )

    with pytest.raises(ValueError, match="cell_size is required"):
        calculate_fg_population_biomass(
            cohort_df=cohort_df,
            density_scope="territory",
        )
