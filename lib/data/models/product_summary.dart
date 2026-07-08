class ProductSummary {
  String productID;
  String productName;

  int totalOrders;
  int pickupCount;
  int deliveryCount;


  ProductSummary({
    required this.productID,
    required this.productName,
    this.totalOrders = 0,
    this.pickupCount = 0,
    this.deliveryCount = 0,
  });
}