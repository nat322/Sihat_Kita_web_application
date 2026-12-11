using Microsoft.EntityFrameworkCore;

namespace SihatKita.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
}
