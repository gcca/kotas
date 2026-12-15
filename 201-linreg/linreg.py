import pandas as pd
import numpy as np
import matplotlib.pyplot as plt

cars = pd.read_csv("cars.csv")

x = cars["speed"]
y = cars["dist"]

m, b = np.polyfit(x, y, 1)

plt.scatter(x, y, label="Cars")
plt.plot(x, m * x + b, color="red", label="Regression")

plt.xlabel("Speed (mph)")
plt.ylabel("Stopping distance (ft)")
plt.legend()
plt.show()
