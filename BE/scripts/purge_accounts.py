"""Idempotently purge accounts whose 30-day grace period has elapsed.

Run manually: python -m BE.scripts.purge_accounts
"""

from __future__ import annotations

from sqlalchemy import delete, select, update

from BE.app.core.config import get_settings
from BE.app.db.models import (
    AcceptanceRecordModel,
    AccountModel,
    ActiveItineraryVersionModel,
    ActiveTripSelectionModel,
    BudgetRevisionModel,
    ExpenseEntryModel,
    ExportRequestModel,
    IdentitySessionModel,
    ItineraryAlternativeModel,
    ItineraryVersionModel,
    ItineraryVersionTransitionModel,
    MutationReceiptModel,
    OneTimeActionModel,
    PasswordHistoryModel,
    PlanningRequestModel,
    RoleAssignmentModel,
    TravelerProfileModel,
    TripActivityModel,
    TripDayModel,
    TripLifecycleEventModel,
    TripModel,
)
from BE.app.db.session import session_scope
from BE.app.modules.identity.provider_models import GoogleIdentityModel, GoogleLoginAttemptModel
from BE.app.modules.identity.security import secret_hash
from BE.app.modules.identity.service import now_utc
from BE.app.modules.trip_groups.models import (
    GroupMemberModel,
    GroupPlanVoteModel,
    GroupSuggestionModel,
    GroupSuggestionVoteModel,
)


def purge_due_accounts() -> int:
    settings = get_settings()
    now = now_utc()
    count = 0
    with session_scope(settings.database_url) as session:
        session.execute(delete(OneTimeActionModel).where(
            OneTimeActionModel.expires_at <= now,
        ))
        session.execute(delete(ExportRequestModel).where(
            ExportRequestModel.expires_at.is_not(None),
            ExportRequestModel.expires_at <= now,
        ))
        accounts = list(session.scalars(select(AccountModel).where(
            AccountModel.status == "deletion_pending",
            AccountModel.purge_after.is_not(None),
            AccountModel.purge_after <= now,
        ).with_for_update()))
        for account in accounts:
            account_id = account.account_id
            # Scrub group participation, private profile snapshots, and votes before
            # anonymizing the account row (in-place anonymization never fires ON DELETE).
            member_ids = select(GroupMemberModel.id).where(
                GroupMemberModel.account_id == account_id
            )
            session.execute(delete(GroupPlanVoteModel).where(
                GroupPlanVoteModel.voter_account_id == account_id
            ))
            session.execute(delete(GroupSuggestionVoteModel).where(
                GroupSuggestionVoteModel.member_id.in_(member_ids)
            ))
            session.execute(delete(GroupSuggestionModel).where(
                GroupSuggestionModel.member_id.in_(member_ids)
            ))
            session.execute(update(GroupMemberModel).where(
                GroupMemberModel.account_id == account_id
            ).values(active=False, account_id=None, display_name="Tài khoản đã xóa"))

            trip_ids = select(TripModel.trip_id).where(
                TripModel.account_id == account_id
            )
            day_ids = select(TripDayModel.day_id).where(
                TripDayModel.trip_id.in_(trip_ids)
            )
            # Clear child planning/expense records that hold RESTRICT FKs to trips/versions.
            session.execute(delete(ActiveItineraryVersionModel).where(
                ActiveItineraryVersionModel.trip_id.in_(trip_ids)
            ))
            session.execute(delete(ItineraryVersionTransitionModel).where(
                ItineraryVersionTransitionModel.trip_id.in_(trip_ids)
            ))
            session.execute(delete(AcceptanceRecordModel).where(
                AcceptanceRecordModel.account_id == account_id
            ))
            session.execute(delete(ItineraryVersionModel).where(
                ItineraryVersionModel.trip_id.in_(trip_ids)
            ))
            session.execute(delete(ItineraryAlternativeModel).where(
                ItineraryAlternativeModel.trip_id.in_(trip_ids)
            ))
            session.execute(delete(PlanningRequestModel).where(
                PlanningRequestModel.trip_id.in_(trip_ids)
            ))
            session.execute(delete(ExpenseEntryModel).where(
                ExpenseEntryModel.trip_id.in_(trip_ids)
            ))
            session.execute(delete(BudgetRevisionModel).where(
                BudgetRevisionModel.trip_id.in_(trip_ids)
            ))
            session.execute(delete(TripActivityModel).where(
                TripActivityModel.day_id.in_(day_ids)
            ))
            session.execute(delete(TripDayModel).where(
                TripDayModel.trip_id.in_(trip_ids)
            ))
            session.execute(delete(ActiveTripSelectionModel).where(
                ActiveTripSelectionModel.account_id == account_id
            ))
            session.execute(delete(MutationReceiptModel).where(
                MutationReceiptModel.account_id == account_id
            ))
            session.execute(delete(TripModel).where(
                TripModel.account_id == account_id
            ))
            session.execute(delete(TravelerProfileModel).where(
                TravelerProfileModel.account_id == account_id
            ))
            session.execute(delete(TripLifecycleEventModel).where(
                TripLifecycleEventModel.account_id == account_id
            ))
            for model in (IdentitySessionModel, OneTimeActionModel,
                          PasswordHistoryModel, RoleAssignmentModel,
                          ExportRequestModel, GoogleIdentityModel, GoogleLoginAttemptModel):
                session.execute(delete(model).where(model.account_id == account_id))
            account.email_normalized = f"purged-{secret_hash(str(account_id))}@invalid.local"
            account.password_hash = "purged"
            account.status = "purged"
            account.verified_at = None
            account.deletion_requested_at = None
            account.updated_at = now
            account.version += 1
            count += 1
    return count


if __name__ == "__main__":
    print(f"purged_accounts={purge_due_accounts()}")
