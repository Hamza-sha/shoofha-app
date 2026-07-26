using System;

namespace Shoofha.Domain.Payments
{
    /// <summary>
    /// The single canonical payment-method vocabulary.
    ///
    /// WHY: the codebase carried THREE different vocabularies for the same two
    /// concepts, and they did not agree:
    ///
    ///   Flutter  checkout_screen.dart:291  sends  "stripe" | "cod"
    ///   .NET     OrdersController.cs:230   tests  == "card"
    ///   .NET     OrderDtos.cs:20           defaults to "cash_on_delivery"
    ///   .NET     CheckoutDtos.cs:26        defaults to "cod"
    ///
    /// The consequence was that the card branch was unreachable from the real
    /// client: Flutter's "stripe" never equalled "card". COD worked only because
    /// "cod" also failed that comparison and fell through to the non-card path —
    /// i.e. the one working payment method worked by accident, not by design.
    ///
    /// Normalising here means a client wording change cannot silently reroute an
    /// order between payment paths again.
    /// </summary>
    public static class PaymentMethods
    {
        /// <summary>Cash on delivery — the only method currently supported.</summary>
        public const string CashOnDelivery = "cash_on_delivery";

        /// <summary>Electronic card payment. Gated off; see FeatureGates.</summary>
        public const string Card = "card";

        /// <summary>
        /// Maps any historical spelling onto a canonical value.
        ///
        /// Returns false for an unrecognised value rather than guessing. Defaulting
        /// an unknown method to COD would create an unpaid order that looks
        /// legitimate; defaulting it to card would attempt a charge nobody asked
        /// for. Both are worse than a 400.
        /// </summary>
        public static bool TryNormalize(string? raw, out string canonical)
        {
            canonical = CashOnDelivery;
            if (string.IsNullOrWhiteSpace(raw)) return false;

            switch (raw.Trim().ToLowerInvariant())
            {
                // COD spellings observed across Flutter, DTO defaults and the DB.
                case "cod":
                case "cash":
                case "cash_on_delivery":
                case "cashondelivery":
                    canonical = CashOnDelivery;
                    return true;

                // Card spellings. "stripe" names the processor rather than the
                // method, but the released client sends it, so it must map.
                case "card":
                case "stripe":
                case "visa":
                case "mastercard":
                case "credit_card":
                    canonical = Card;
                    return true;

                default:
                    return false;
            }
        }

        public static bool IsCard(string? raw) =>
            TryNormalize(raw, out var canonical) && canonical == Card;

        public static bool IsCashOnDelivery(string? raw) =>
            TryNormalize(raw, out var canonical) && canonical == CashOnDelivery;
    }
}
