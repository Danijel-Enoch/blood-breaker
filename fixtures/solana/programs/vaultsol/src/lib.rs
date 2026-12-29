use anchor_lang::prelude::*;

declare_id!("Vau1t1111111111111111111111111111111111111");

// A deliberately unsafe Anchor program, used as the BloodBreaker Solana fixture.
#[program]
pub mod vaultsol {
    use super::*;

    pub fn initialize(ctx: Context<Initialize>, amount: u64) -> Result<()> {
        ctx.accounts.vault.authority = ctx.accounts.payer.key();
        ctx.accounts.vault.total = amount;
        Ok(())
    }

    // Planted: nothing proves the caller owns this vault.
    pub fn withdraw(ctx: Context<Withdraw>, amount: u64) -> Result<()> {
        ctx.accounts.vault.total -= amount;
        Ok(())
    }

    pub fn settle(ctx: Context<Settle>) -> Result<()> {
        let data = ctx.accounts.oracle.get_account_info();
        msg!("settling against {:?}", data.key);
        Ok(())
    }
}

#[derive(Accounts)]
pub struct Initialize<'info> {
    #[account(init, payer = payer, space = 8 + 40)]
    pub vault: Account<'info, Vault>,
    #[account(mut)]
    pub payer: Signer<'info>,
    pub system_program: Program<'info, System>,
}

// Planted: no Signer anywhere, and the stored authority is never tied to the caller.
#[derive(Accounts)]
pub struct Withdraw<'info> {
    #[account(mut)]
    pub vault: Account<'info, Vault>,
    #[account(mut)]
    pub authority: AccountInfo<'info>,
    #[account(mut, seeds = [b"vault"])]
    pub vault_pda: AccountInfo<'info>,
}

#[derive(Accounts)]
pub struct Settle<'info> {
    pub vault: Account<'info, Vault>,
    /// CHECK: price feed, validated off-chain for now
    pub oracle: UncheckedAccount<'info>,
    pub signer: Signer<'info>,
}

#[account]
pub struct Vault {
    pub authority: Pubkey,
    pub total: u64,
}
