using Shoofha.Infrastructure.Services;
using Xunit;

namespace Shoofha.Tests
{
    public class SlugGeneratorTests
    {
        [Fact]
        public void Latin_name_becomes_dashed_lowercase()
        {
            Assert.Equal("cool-shop", SlugGenerator.Generate("Cool  Shop"));
        }

        [Fact]
        public void Arabic_only_name_falls_back_to_store_prefix()
        {
            var slug = SlugGenerator.Generate("متجر الأزياء");
            Assert.StartsWith("store-", slug);
            Assert.True(slug.Length > "store-".Length);
        }

        [Fact]
        public void Empty_name_falls_back_to_store_prefix()
        {
            Assert.StartsWith("store-", SlugGenerator.Generate(""));
        }

        [Fact]
        public void Mixed_name_keeps_ascii_segment()
        {
            Assert.Equal("nike-عربي", SlugGenerator.Generate("Nike عربي"));
        }
    }
}
