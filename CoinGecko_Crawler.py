import pandas as pd
from pycoingecko import CoinGeckoAPI
import requests
import random
import time
import os
from datetime import datetime
import io

# Initialize CoinGecko API
cg = CoinGeckoAPI()

# Create directory for volume data
os.makedirs('volume_data', exist_ok=True)


# Function to fetch coin metadata and CSV data
def fetch_coins_data(num_coins=2):
    try:
        print("Fetching coin list from CoinGecko API...")
        coins = cg.get_coins_list()
        sampled_coins = random.sample(coins, min(num_coins * 2, len(coins)))
        coin_data = []
        skipped_coins = []

        # Load existing metadata if it exists
        metadata_file = 'crypto_metadata.csv'
        existing_ids = set()
        if os.path.exists(metadata_file):
            existing_df = pd.read_csv(metadata_file)
            existing_ids = set(existing_df['id'].str.lower())

        for coin in sampled_coins:
            coin_id = coin['id']
            if coin_id.lower() in existing_ids:
                print(f"Skipping {coin_id}: Already in metadata")
                continue
            print(f"Processing {coin_id}...")
            try:
                # Fetch metadata via API
                coin_info = cg.get_coin_by_id(
                    id=coin_id,
                    localization=False,
                    tickers=False,
                    market_data=True,
                    community_data=False,
                    developer_data=False,
                    sparkline=False
                )
                # Check for existing CSV or download new
                csv_path = f"volume_data/{coin_id}.csv"
                if os.path.exists(csv_path):
                    csv_data = pd.read_csv(csv_path)
                    print(f"Using existing CSV for {coin_id}")
                else:
                    csv_url = f"https://www.coingecko.com/price_charts/export/{coin_id}/usd.csv"
                    headers = {'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36'}
                    for attempt in range(3):
                        try:
                            response = requests.get(csv_url, headers=headers)
                            response.raise_for_status()
                            break
                        except requests.exceptions.HTTPError as e:
                            if response.status_code == 429:
                                print(f"Rate limit hit for {coin_id}, retrying after 60s...")
                                time.sleep(60)
                                continue
                            raise
                    else:
                        raise Exception(f"Failed to download CSV for {coin_id} after 3 attempts")
                    csv_data = pd.read_csv(io.StringIO(response.text))
                    csv_data.to_csv(csv_path, index=False)

                if not csv_data.empty and 'snapped_at' in csv_data.columns:
                    csv_data['snapped_at'] = pd.to_datetime(csv_data['snapped_at'], errors='coerce', utc=True)
                    csv_data = csv_data.dropna(subset=['snapped_at'])
                    if not csv_data.empty:
                        first_trading_date = csv_data['snapped_at'].min()
                        data = {
                            'id': coin_id,
                            'name': coin_info.get('name', ''),
                            'symbol': coin_info.get('symbol', '').upper(),
                            'launch_date': first_trading_date,
                            'blockchain_type': 'standalone' if coin_info.get(
                                'asset_platform_id') is None else 'referral',
                            'coin_type': 'coin' if coin_info.get('asset_platform_id') is None else 'token',
                            'mining_status': 'minable' if 'mining' in coin_info.get('categories',
                                                                                    []) else 'non-minable',
                            'headquarters_location': coin_info.get('country_origin', 'unknown'),
                            'market_cap': coin_info.get('market_data', {}).get('market_cap', {}).get('usd', 0),
                            'status': 'dead' if coin_info.get('market_data') is None else 'active'
                        }
                        coin_data.append(data)
                        print(f"Saved data for {coin_id}")
                    else:
                        skipped_coins.append((coin_id, "Empty or invalid CSV data"))
                        print(f"Skipped {coin_id}: Empty or invalid CSV data")
                else:
                    skipped_coins.append((coin_id, "Missing snapped_at or empty CSV"))
                    print(f"Skipped {coin_id}: Missing snapped_at or empty CSV")
            except Exception as e:
                skipped_coins.append((coin_id, str(e)))
                print(f"Error processing {coin_id}: {e}")
            time.sleep(2)
            if len(coin_data) >= num_coins:
                break

        df = pd.DataFrame(coin_data)
        if not df.empty:
            # Append to existing metadata or create new
            if os.path.exists(metadata_file):
                existing_data_df = pd.concat([existing_df, df], ignore_index=True)
                existing_data_df.to_csv(metadata_file, index=False)
            else:
                df.to_csv('crypto_metadata.csv', index=False)
            print("Metadata appended or saved to crypto_metadata.csv")
            with open('skipped_coins.log', 'a') as f:
                for coin_id, reason in skipped_coins:
                    f.write(f"{coin_id}: {reason}\n")
            print("Skipped coins logged to skipped_coins.log")
        else:
            print("No new valid coins found")
        return df, skipped_coins
    except Exception as e:
        print(f"Error fetching coins: {e}")
        return pd.DataFrame(), skipped_coins


# Main execution
if __name__ == "__main__":
    metadata_df, skipped = fetch_coins_data(num_coins=2500)
    if not metadata_df.empty:
        print(f"Collected metadata for {len(metadata_df)} new coins")
    else:
        print("Failed to collect new metadata")


# Post-processing
for coin_id in metadata_df['id']:
    csv_path = f"volume_data/{coin_id}.csv"
    df = pd.read_csv(csv_path)
    df = df.dropna(subset=['snapped_at', 'total_volume'])
    df = df[df['total_volume'] >= 0]
    df.to_csv(csv_path, index=False)

# ────────────────────────────────────────────────────────────────
# Update metadata after volume cleaning
# ────────────────────────────────────────────────────────────────
print("Updating crypto_metadata.csv with cleaned volume information...")

for idx, row in metadata_df.iterrows():
    coin_id = row['id']
    csv_path = f"volume_data/{coin_id}.csv"
    if os.path.exists(csv_path):
        vol_df = pd.read_csv(csv_path)
        if not vol_df.empty:
            # Re-calculate earliest trading date from cleaned CSV
            vol_df['snapped_at'] = pd.to_datetime(vol_df['snapped_at'], errors='coerce')
            earliest = vol_df['snapped_at'].min()
            if pd.notna(earliest):
                metadata_df.at[idx, 'launch_date'] = earliest

# Save updated metadata
metadata_df.to_csv('crypto_metadata.csv', index=False)
print(f"crypto_metadata.csv updated with cleaned launch dates for {len(metadata_df)} coins")