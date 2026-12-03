/// Quantities are stored as scaled integers (×1000), money as minor units.
/// One constant shared by the client, server, and import/export.
const int qtyScale = 1000;

/// Converts a scaled quantity to a display decimal.
double scaledToDecimal(int scaled) => scaled / qtyScale;

/// Converts a whole-unit decimal to a scaled quantity, rounding half away
/// from zero.
int decimalToScaled(double value) => (value * qtyScale).round();
