import { PrismaPg } from '@prisma/adapter-pg';
import pg from 'pg';
import { PrismaClient } from '../generated/prisma/client.ts';

function extractSchemaName(databaseUrl) {
  try {
    const parsedUrl = new URL(databaseUrl);
    const schemaParam = parsedUrl.searchParams.get('schema');
    if (schemaParam && schemaParam.trim().length > 0) {
      return schemaParam.trim();
    }
  } catch {
    return undefined;
  }
  return undefined;
}

export function createPrismaConnection(databaseUrl) {
  const pool = new pg.Pool({
    connectionString: databaseUrl,
  });

  const schema = extractSchemaName(databaseUrl);
  const adapterOptions = schema ? { schema } : undefined;
  const adapter = new PrismaPg(pool, adapterOptions);
  const prisma = new PrismaClient({ adapter });

  let closed = false;

  return {
    prisma,
    pool,
    async close() {
      if (closed) {
        return;
      }
      closed = true;
      await prisma.$disconnect();
      await pool.end();
    },
  };
}
