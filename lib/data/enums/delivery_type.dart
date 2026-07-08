enum DeliveryType {
  takeaway,
  homeDelivery,
}
extension DeliveryTypeExtension on DeliveryType {
  String get value {
    switch (this) {
      case DeliveryType.takeaway:
        return "take_away";
      case DeliveryType.homeDelivery:
        return "home_delivery";
    }
  }

  static DeliveryType fromString(String? value) {
    switch (value) {
      case "take_away":
        return DeliveryType.takeaway;
      case "home_delivery":
        return DeliveryType.homeDelivery;
      default:
        return DeliveryType.takeaway; // fallback
    }
  }
}