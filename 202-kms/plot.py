import sys
import json
import pandas as pd
import matplotlib.pyplot as plt

data = json.load(sys.stdin)

points = pd.DataFrame(data["points"])
centroids = pd.DataFrame(data["centroids"])
labels = data["labels"]

plt.scatter(
    points.X,
    points.Y,
    c=labels,
    cmap="viridis",
    alpha=0.7,
)

plt.scatter(
    centroids.X,
    centroids.Y,
    color="red",
    marker="X",
    s=200,
    label="Centroids",
)

plt.xlabel("Petal length (cm)")
plt.ylabel("Petal width (cm)")
plt.title("K-means — Iris")
plt.axis("equal")
plt.legend()
plt.show()
