import pandas as pd
import geopandas as gpd

gdf = pd.read_pickle("path/to/your_file.pkl")

# Optional: confirm it loaded as a GeoDataFrame
print(gdf.dtypes)