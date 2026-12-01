from collections import defaultdict
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.dto import (
    MemberBalanceDto,
    SuggestedTransferDto,
    TripBalancesResponse,
    UserDto,
)
from app.models import Dispute, Expense, SettlementTransfer, Trip, TripMember
from domain.enums import DisputeStatus, TransferStatus


async def calculate_trip_balances(db: AsyncSession, trip: Trip) -> TripBalancesResponse:
    """Calculate member net balances and minimal debt-settlement transfers."""
    exp_result = await db.execute(
        select(Expense)
        .options(selectinload(Expense.shares), selectinload(Expense.disputes))
        .where(Expense.trip_id == trip.id)
    )
    expenses = exp_result.scalars().all()

    tr_result = await db.execute(
        select(SettlementTransfer).where(SettlementTransfer.trip_id == trip.id)
    )
    transfers = tr_result.scalars().all()

    paid_by_user: dict[UUID, int] = defaultdict(int)
    shares_by_user: dict[UUID, int] = defaultdict(int)
    sent_confirmed: dict[UUID, int] = defaultdict(int)
    received_confirmed: dict[UUID, int] = defaultdict(int)

    total_spent = 0
    has_open_disputes = False

    for exp in expenses:
        total_spent += exp.amount
        paid_by_user[exp.paid_by_user_id] += exp.amount
        if exp.is_disputed or any(d.status == DisputeStatus.OPEN for d in exp.disputes):
            has_open_disputes = True
        for share in exp.shares:
            shares_by_user[share.user_id] += share.amount

    has_pending_transfers = False
    for tr in transfers:
        if tr.status == TransferStatus.CONFIRMED:
            sent_confirmed[tr.from_user_id] += tr.amount
            received_confirmed[tr.to_user_id] += tr.amount
        elif tr.status == TransferStatus.MARKED_PAID:
            has_pending_transfers = True

    member_balances: list[MemberBalanceDto] = []
    creditors: list[tuple[UserDto, int]] = []
    debtors: list[tuple[UserDto, int]] = []

    for member in trip.members:
        uid = member.user_id
        user_dto = UserDto.model_validate(member.user)
        paid = paid_by_user[uid]
        share = shares_by_user[uid]
        sent = sent_confirmed[uid]
        received = received_confirmed[uid]
        net = paid - share + sent - received

        member_balances.append(
            MemberBalanceDto(
                user=user_dto,
                paid_amount=paid,
                share_amount=share,
                sent_confirmed=sent,
                received_confirmed=received,
                net_balance=net,
            )
        )
        if net > 0:
            creditors.append((user_dto, net))
        elif net < 0:
            debtors.append((user_dto, -net))

    # Greedy debt simplification: match largest debtor with largest creditor
    creditors.sort(key=lambda item: item[1], reverse=True)
    debtors.sort(key=lambda item: item[1], reverse=True)

    suggested_transfers: list[SuggestedTransferDto] = []
    ci, di = 0, 0
    while ci < len(creditors) and di < len(debtors):
        cred_user, cred_amt = creditors[ci]
        debt_user, debt_amt = debtors[di]
        transfer_amt = min(cred_amt, debt_amt)
        if transfer_amt > 0:
            suggested_transfers.append(
                SuggestedTransferDto(
                    from_user=debt_user,
                    to_user=cred_user,
                    amount=transfer_amt,
                )
            )
        cred_amt -= transfer_amt
        debt_amt -= transfer_amt
        creditors[ci] = (cred_user, cred_amt)
        debtors[di] = (debt_user, debt_amt)
        if cred_amt == 0:
            ci += 1
        if debt_amt == 0:
            di += 1

    is_settled = (
        all(mb.net_balance == 0 for mb in member_balances)
        and not has_open_disputes
        and not has_pending_transfers
    )

    return TripBalancesResponse(
        trip_id=trip.id,
        total_spent=total_spent,
        is_settled=is_settled,
        has_open_disputes=has_open_disputes,
        has_pending_transfers=has_pending_transfers,
        member_balances=member_balances,
        suggested_transfers=suggested_transfers,
    )
