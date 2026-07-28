using System;
using System.Collections.Generic;

namespace Shoofha.Domain.Payments
{
    /// <summary>
    /// Converts a decimal money amount into the integer minor units a payment
    /// processor expects.
    ///
    /// WHY THIS EXISTS: `OrdersController` computed
    /// `Amount = (long)(order.Total * 100)` with `Currency = "usd"` hardcoded,
    /// while the very same order row was written with `Currency = "JOD"`. Two
    /// separate defects in one expression:
    ///
    ///   1. A JOD total was being charged as USD. 45.00 JOD became $45.00.
    ///   2. Even with the currency corrected, `* 100` is WRONG for JOD. The
    ///      Jordanian dinar has THREE decimal places, so its minor unit is the
    ///      fils (1 JOD = 1000 fils), not a hundredth. Multiplying by 100 would
    ///      undercharge by a factor of ten.
    ///
    /// Currency exponents are not a detail that can be guessed per call site,
    /// which is why this is one table consulted in one place.
    /// </summary>
    public static class PaymentCurrency
    {
        /// <summary>
        /// Number of decimal places by ISO-4217 currency code.
        ///
        /// Only currencies this product actually handles are listed. An unknown
        /// code throws rather than defaulting to 2 — a silent default is how a
        /// three-decimal currency gets charged as a two-decimal one.
        /// </summary>
        private static readonly IReadOnlyDictionary<string, int> Exponents =
            new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase)
            {
                // Three-decimal currencies. Note for Stripe specifically: these
                // must be submitted with the final digit 0, because Stripe
                // processes them at two-decimal granularity. See
                // EnsureProcessorCompatible below.
                ["JOD"] = 3, // Jordanian dinar — the product's display currency
                ["KWD"] = 3,
                ["BHD"] = 3,
                ["OMR"] = 3,
                ["TND"] = 3,

                // Two-decimal currencies.
                ["USD"] = 2,
                ["EUR"] = 2,
                ["GBP"] = 2,
                ["AED"] = 2,
                ["SAR"] = 2,
                ["EGP"] = 2,

                // Zero-decimal currencies — `* 100` would overcharge 100x.
                ["JPY"] = 0,
                ["KRW"] = 0,
            };

        public static bool IsKnown(string currency) =>
            !string.IsNullOrWhiteSpace(currency) && Exponents.ContainsKey(currency);

        public static int ExponentFor(string currency)
        {
            if (string.IsNullOrWhiteSpace(currency))
                throw new ArgumentException("Currency is required.", nameof(currency));

            if (!Exponents.TryGetValue(currency, out var exponent))
                throw new NotSupportedException(
                    $"Currency '{currency}' has no configured minor-unit exponent. " +
                    "Add it deliberately rather than assuming two decimal places.");

            return exponent;
        }

        /// <summary>
        /// Converts <paramref name="amount"/> to integer minor units.
        ///
        /// Takes a <see cref="decimal"/> on purpose. The Order entity currently
        /// stores money as `double`, which cannot represent 0.1 exactly and is the
        /// wrong type for money (see CLAUDE.md). Accepting only decimal here means
        /// the conversion boundary is exact even while the storage type is still
        /// being migrated, and forces every caller to make the cast explicit.
        /// </summary>
        public static long ToMinorUnits(decimal amount, string currency)
        {
            if (amount < 0)
                throw new ArgumentOutOfRangeException(nameof(amount), "Amount cannot be negative.");

            var exponent = ExponentFor(currency);
            var factor = Pow10(exponent);

            var scaled = amount * factor;

            // Reject fractional minor units instead of rounding silently: a total
            // that does not land on a whole minor unit means an upstream rounding
            // bug, and quietly rounding it here would hide a real money defect.
            var rounded = Math.Round(scaled, MidpointRounding.ToEven);
            if (Math.Abs(scaled - rounded) > 0.0000001m)
            {
                throw new InvalidOperationException(
                    $"Amount {amount} is not expressible in whole minor units of {currency} " +
                    $"({exponent} decimal places).");
            }

            return (long)rounded;
        }

        /// <summary>
        /// Converts minor units back to a decimal amount. Used to check a webhook's
        /// reported amount against the stored order total.
        /// </summary>
        public static decimal FromMinorUnits(long minorUnits, string currency) =>
            minorUnits / Pow10(ExponentFor(currency));

        /// <summary>
        /// Validates that <paramref name="minorUnits"/> can actually be submitted to
        /// Stripe for <paramref name="currency"/>.
        ///
        /// Stripe supports three-decimal currencies but processes them at
        /// two-decimal granularity: the amount must be a multiple of 10 minor
        /// units. 45.678 JOD (45678 fils) is therefore not chargeable, while
        /// 45.670 JOD (45670 fils) is. Catching this before the API call turns an
        /// opaque processor error into a clear, local failure.
        /// </summary>
        public static bool IsStripeSubmittable(long minorUnits, string currency, out string? reason)
        {
            var exponent = ExponentFor(currency);

            if (minorUnits <= 0)
            {
                reason = "Amount must be greater than zero.";
                return false;
            }

            if (exponent == 3 && minorUnits % 10 != 0)
            {
                reason =
                    $"{currency} is a three-decimal currency; Stripe requires the amount to be a " +
                    "multiple of 10 minor units (i.e. the final digit must be 0).";
                return false;
            }

            reason = null;
            return true;
        }

        private static decimal Pow10(int exponent)
        {
            decimal result = 1m;
            for (var i = 0; i < exponent; i++) result *= 10m;
            return result;
        }
    }
}
