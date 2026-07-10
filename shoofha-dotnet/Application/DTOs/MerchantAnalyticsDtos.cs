namespace Shoofha.Application.DTOs
{
    public class MerchantStatsDto
    {
        public int Views { get; set; }
        public int Clicks { get; set; }
        public double AddToCartRate { get; set; } // Percentage e.g. 4.5%
        public double ConversionRate { get; set; } // Percentage e.g. 2.1%
        public double Revenue { get; set; }
        public int RepeatCustomersCount { get; set; }
        public double LiveShoppingPerformance { get; set; } // aggregate score or sales from live
    }
}
