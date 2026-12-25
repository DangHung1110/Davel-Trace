"""Keep a small private group banner separate from polling responses."""

import sqlalchemy as sa
from alembic import op

revision = "026_004"
down_revision = "026_003"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("trip_groups", sa.Column("cover_id", sa.String(36), nullable=True))
    op.add_column("trip_groups", sa.Column("cover_jpeg", sa.LargeBinary(), nullable=True))


def downgrade():
    op.drop_column("trip_groups", "cover_jpeg")
    op.drop_column("trip_groups", "cover_id")
