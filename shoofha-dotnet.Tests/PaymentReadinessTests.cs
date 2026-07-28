using System;
using Shoofha.Domain.Payments;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// Money-conversion and payment-vocabulary tests.
    ///
    /// These pin down the two defects that made the card path wrong rather than
    /// merely incomplete:
    ///
    ///   * `Amount = (long)(order.Total * 100)` with `Currency = "usd"` hardcoded,
    ///     on an order row written as JOD;
    ///   * three disagreeing payment-method vocabularies, which made the card
    ///     branch unreachable from the real client and left COD working only by
    ///     accident.
    ///
    /// They are pure unit tests: no Stripe key, no network, no database.
    /// </summary>
    public class PaymentCurrencyTests
    {
        [Fact]
        public void Jod_is_a_three_decimal_currency()
        {
            // The heart of the bug. 1 JOD = 1000 fils, so `* 100` undercharges 10x.
            Assert.Equal(3, PaymentCurrency.ExponentFor("JOD"));
            Assert.Equal(45_000L, PaymentCurrency.ToMinorUnits(45.000m, "JOD"));

            // What the old code would have produced for the same total.
            Assert.NotEqual(4_500L, PaymentCurrency.ToMinorUnits(45.000m, "JOD"));
        }

        [Fact]
        public void Two_decimal_currencies_use_hundredths()
        {
            Assert.Equal(4_500L, PaymentCurrency.ToMinorUnits(45.00m, "USD"));
            Assert.Equal(4_500L, PaymentCurrency.ToMinorUnits(45.00m, "EUR"));
        }

        [Fact]
        public void Zero_decimal_currencies_are_not_multiplied()
        {
            // `* 100` would have overcharged a JPY amount one hundredfold.
            Assert.Equal(4_500L, PaymentCurrency.ToMinorUnits(4500m, "JPY"));
        }

        [Fact]
        public void Currency_lookup_is_case_insensitive()
        {
            Assert.Equal(
                PaymentCurrency.ToMinorUnits(10m, "JOD"),
                PaymentCurrency.ToMinorUnits(10m, "jod"));
        }

        [Fact]
        public void Unknown_currency_throws_rather_than_assuming_two_decimals()
        {
            // A silent default to 2 is exactly how a three-decimal currency ends up
            // charged as a two-decimal one.
            Assert.Throws<NotSupportedException>(() => PaymentCurrency.ExponentFor("XYZ"));
            Assert.Throws<NotSupportedException>(() => PaymentCurrency.ToMinorUnits(1m, "XYZ"));
        }

        [Fact]
        public void Empty_currency_is_rejected()
        {
            Assert.Throws<ArgumentException>(() => PaymentCurrency.ExponentFor(""));
            Assert.Throws<ArgumentException>(() => PaymentCurrency.ExponentFor("   "));
        }

        [Fact]
        public void Negative_amount_is_rejected()
        {
            Assert.Throws<ArgumentOutOfRangeException>(
                () => PaymentCurrency.ToMinorUnits(-1m, "JOD"));
        }

        [Fact]
        public void Amount_that_is_not_a_whole_minor_unit_is_rejected()
        {
            // 10.0001 JOD is 10000.1 fils — not expressible. Rounding it silently
            // would conceal an upstream rounding bug in the order total.
            Assert.Throws<InvalidOperationException>(
                () => PaymentCurrency.ToMinorUnits(10.0001m, "JOD"));

            Assert.Throws<InvalidOperationException>(
                () => PaymentCurrency.ToMinorUnits(10.001m, "USD"));
        }

        [Fact]
        public void Round_trip_preserves_the_amount()
        {
            foreach (var (amount, currency) in new[]
                     {
                         (45.500m, "JOD"), (0.001m, "JOD"), (19.99m, "USD"), (4500m, "JPY")
                     })
            {
                var minor = PaymentCurrency.ToMinorUnits(amount, currency);
                Assert.Equal(amount, PaymentCurrency.FromMinorUnits(minor, currency));
            }
        }

        [Fact]
        public void Stripe_requires_three_decimal_amounts_to_end_in_zero()
        {
            // Stripe supports JOD but processes it at two-decimal granularity, so
            // the amount must be a multiple of 10 minor units.
            Assert.True(PaymentCurrency.IsStripeSubmittable(45_670L, "JOD", out _));

            Assert.False(PaymentCurrency.IsStripeSubmittable(45_678L, "JOD", out var reason));
            Assert.Contains("multiple of 10", reason);
        }

        [Fact]
        public void Two_decimal_amounts_have_no_multiple_of_ten_restriction()
        {
            Assert.True(PaymentCurrency.IsStripeSubmittable(1_999L, "USD", out _));
        }

        [Fact]
        public void Zero_or_negative_amounts_are_not_submittable()
        {
            Assert.False(PaymentCurrency.IsStripeSubmittable(0L, "JOD", out _));
            Assert.False(PaymentCurrency.IsStripeSubmittable(-100L, "USD", out _));
        }
    }

    public class PaymentMethodVocabularyTests
    {
        [Theory]
        [InlineData("cod")]
        [InlineData("COD")]
        [InlineData("cash")]
        [InlineData("cash_on_delivery")]
        [InlineData("  cash_on_delivery  ")]
        public void All_cod_spellings_normalize_to_one_value(string raw)
        {
            Assert.True(PaymentMethods.TryNormalize(raw, out var canonical));
            Assert.Equal(PaymentMethods.CashOnDelivery, canonical);
            Assert.True(PaymentMethods.IsCashOnDelivery(raw));
            Assert.False(PaymentMethods.IsCard(raw));
        }

        [Theory]
        [InlineData("card")]
        [InlineData("stripe")]   // what the released Flutter client actually sends
        [InlineData("STRIPE")]
        [InlineData("visa")]
        [InlineData("credit_card")]
        public void All_card_spellings_normalize_to_one_value(string raw)
        {
            Assert.True(PaymentMethods.TryNormalize(raw, out var canonical));
            Assert.Equal(PaymentMethods.Card, canonical);
            Assert.True(PaymentMethods.IsCard(raw));
            Assert.False(PaymentMethods.IsCashOnDelivery(raw));
        }

        [Fact]
        public void The_original_mismatch_is_fixed()
        {
            // The exact historical bug: Flutter sent "stripe", the controller tested
            // == "card", so the card branch was unreachable from the real client.
            Assert.NotEqual("stripe", PaymentMethods.Card);
            Assert.True(PaymentMethods.IsCard("stripe"));

            // And COD must NOT be mistaken for card — this is what kept the one
            // working payment method working.
            Assert.False(PaymentMethods.IsCard("cod"));
        }

        [Theory]
        [InlineData(null)]
        [InlineData("")]
        [InlineData("   ")]
        [InlineData("bitcoin")]
        [InlineData("paypal")]
        [InlineData("cash_on_deliverysomething")]
        public void Unknown_methods_are_rejected_not_defaulted(string? raw)
        {
            // Defaulting to COD would create a plausible-looking unpaid order;
            // defaulting to card would attempt an unrequested charge. Both are
            // worse than refusing.
            Assert.False(PaymentMethods.TryNormalize(raw, out _));
            Assert.False(PaymentMethods.IsCard(raw));
            Assert.False(PaymentMethods.IsCashOnDelivery(raw));
        }

        [Fact]
        public void Canonical_values_are_the_database_vocabulary()
        {
            // Order.PaymentMethod's comment documents these two values; keep the
            // constants aligned with what is already persisted.
            Assert.Equal("cash_on_delivery", PaymentMethods.CashOnDelivery);
            Assert.Equal("card", PaymentMethods.Card);
        }
    }
}
